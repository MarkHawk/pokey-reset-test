; pokeyreset.s: what does a real POKEY return from RANDOM just after the SKCTL reset
; sequence Battlezone (Atari, 1980) uses at game start?
;
; Mode A (sweep): for every clock 20-260 after the SKCTL=7 write, 64 trials of
;   SKCTL=0, 56 clocks, SKCTL=7, k clocks, LDA RANDOM. Main measurement.
; Mode B (Battlezone): RANDOM at 42, 96 and 219 or 221 clocks after SKCTL=7 (alternate
;   trials), 1,048,576 trials, every distinct triple counted.
; Flow: title (ui.s), the sweep, then a verdict screen with a result code, graphics and
; music (ui.s, gfx.s, sound.s); Mode B is the optional "deep scan" (START on the verdict).
; The measurement routines (trials, sweep, Mode B, analysis) are those of the first draft; the
; presentation code runs only when no trial is running, with interrupts off during trials.
;
; Timing: every trial starts with INC WSYNC twice, so it always starts at the same point of a
; scan line; the only DMA during trials is ANTIC's memory refresh (9 cycles a line), and the
; delay tables in timing.inc (tools/timing.py) place each SKCTL write and RANDOM read on its
; target clock with the refresh cycles counted. docs/TIMING.md has the proof.
;
; Original code. No ROM data from Battlezone or the Atari OS. MIT licence (LICENSE).

        .setcpu "6502"
        .include "hw.inc"
        .include "timing.inc"           ; tables and sled sizes, generated (RODATA)
        .include "zp.inc"               ; presentation zero page ($40-$7F, $D4-$FF)

; ---------------------------------------------------------------- fixed memory
; (needs 32K: everything from $6200 up is set up at run time, never loaded)
SCREEN   = $6200                        ; 40 x 24 text screen
DL_FULL  = $65C0                        ; 32 bytes, straight after it
BAND_A   = $6600                        ; graphics band, 64 lines x 40 bytes, buffer A
FONT     = $7000                        ; the character set, loaded in place (below $7C20: see below)
BAND_B   = $7400                        ; graphics band, buffer B (neither crosses a 4K line)
DL_V     = $7E00                        ; title / verdict display list (under 100 bytes)
HEADBUF  = $7E80                        ; 3 headline rows x 20
STATBUF  = $7F00                        ; 2 status lines (80 bytes) shown during trials
DL_STAT  = $7F60                        ; 9 bytes
; On a 32K machine the OS puts its screen at $7C20-$7FFF and clears it whenever it starts (at
; boot and on RESET, before DOSINI brings us back). Only buffers rebuilt at run time live there.
VDSLST   = $0200                        ; OS vectors: display list interrupt,
VVBLKI   = $0222                        ; immediate vertical blank
MAXENT   = 16                           ; distinct Battlezone triples kept
VC_FIRST = 17                           ; first VCOUNT with no display DMA (line 34)

; ---------------------------------------------------------------- zero page
ptr     = $80           ; screen pointer
sptr    = $82           ; string pointer
ptr2    = $84
ptr3    = $86
tmp     = $88
tmp2    = $89
si      = $8A           ; sweep index 0-240
cnt     = $8B
v1      = $8C
n1      = $8D
v2      = $8E
n2      = $8F
nx      = $90
num     = $91           ; 4 bytes, for decimal output
lb0     = $95           ; LFSR state (17 bits)
lb1     = $96
lb2     = $97
in8     = $98
in0     = $99
vlimit  = $9A
ispal   = $9B
isxl    = $9C
tr      = $9D           ; 4 bytes: Battlezone trials done
oth     = $A1           ; 4 bytes: triples not kept
nent    = $A5
r1v     = $A6
r2v     = $A7
r3v     = $A8
c3v     = $A9           ; 1 = third read at 219, 0 = at 221
dval    = $AA           ; signed offset
bestd   = $AB
bestm   = $AC
steady  = $AD
varied  = $AE
class   = $AF
edgelo  = $B0
crc     = $B1           ; 2 bytes
crcv    = $B3           ; 2 bytes
crcn    = $B5           ; 2 bytes
pos     = $B7           ; 3 bytes: LFSR position during the start-state search
keep    = $BA           ; 3 bytes
qpos    = $BD           ; 3 bytes: start state found
danger  = $C0           ; 0 none, 1 sometimes, 2 always
inv     = $C1           ; $80 = print inverse
page    = $C2
j       = $C3
m       = $C4
ddrb    = $C5
lagn    = $C6
cand    = $C7
n88     = $C8           ; 4 bytes: trials with TEMP1 = $88
didx    = $CC           ; draw index
ent_i   = $CD
dt0     = $D0           ; putdec temporaries
dt1     = $D1
dt2     = $D2
oi      = $D3

; classes
C_EXACT = 0
C_OFF   = 1
C_EDGE  = 2
C_LAG   = 3
C_FREE  = 4
C_STATE = 5
C_NOFIT = 6

; ---------------------------------------------------------------- file headers
        .segment "XEXHDR"
        .word $FFFF
        .word prog_start, prog_end - 1
        .segment "FONTHDR"              ; the character set: its own XEX segment at FONT
        .word FONT, FONT + $3FF
        .segment "RUNHDR"
        .word $02E0, $02E1, prog_start
        .segment "BOOTHDR"
        .byte 0, 0                      ; flags, boot sector count (set by tools/mkatr.py)
        .word $1FFA                     ; load address: the boot loader runs load+6 = prog_start
        .word boot_init

; ---------------------------------------------------------------- macros
.macro SETPTR row, col
        lda #<(SCREEN + (row) * 40 + (col))
        sta ptr
        lda #>(SCREEN + (row) * 40 + (col))
        sta ptr + 1
.endmacro

; the release, as the title, verdict and combined screens show it (at most 8 characters)
.define VERSION "V1.2"
.assert .strlen(VERSION) <= 4, error, "VERSION: the deep-scan totals header has room for 4 characters"

.macro STR text
        jsr puts_inline
        .byte text, 0
.endmacro

.macro PRINT row, col, text        ; 6 bytes plus the text (SETPTR and STR took 12)
        jsr print_inline
        .word SCREEN + (row) * 40 + (col)
        .byte text, 0
.endmacro

; A = back: set the JMP at jl to land (back) bytes before the sled tail at el
.macro PATCH jl, el
        sta tmp
        lda #<el
        sec
        sbc tmp
        sta jl + 1
        lda #>el
        sbc #0
        sta jl + 2
.endmacro

; ---------------------------------------------------------------- start
        .segment "CODE"
prog_start:
        sei
        cld
        ldx #$FF
        txs
        lda #0
        sta NMIEN               ; no VBI, no DLI
        sta IRQEN
        sta DMACTL
        sta AUDCTL              ; 17-bit poly, as Battlezone
        sta AUDC1
        sta AUDC2
        sta AUDC3
        sta AUDC4
        sta GRACTL
        sta PRIOR
        sta GRAFP0
        sta GRAFP1
        sta GRAFP2
        sta GRAFP3
        sta GRAFM
        lda #<prog_start        ; RESET: the OS warm start calls DOSINI when BOOT? bit 0 is
        sta DOSINI              ; set: send it back here, so RESET reruns the test from the
        lda #>prog_start        ; title (the program never returns to DOS or BASIC)
        sta DOSINI + 1
        lda BOOTQ
        ora #1
        sta BOOTQ
        lda #0
        sta COLDST              ; a warm start, not a cold one
        jsr memcheck            ; stops here, with a message, on a 16K machine
        jsr detect
        jsr make_poly
        jsr setup_display
        jsr ui_init
        jsr title
run_all:
        lda #2
        sta uistate
        jsr scan_prepare        ; interrupts off, POKEY as v1.0 had it
        jsr do_sweep
        jsr nine_check
        jsr analyse
        jsr decide
        jsr make_code
        lda #0
        sta deep_done
        lda #1
        sta vsound
        jmp show_verdict

boot_init:
        rts

; ---------------------------------------------------------------- memory check (below $4000)
; On a 16K machine the program's upper part never loaded: say so with the machine's own
; character set and stop. Everything this needs is in the first 16K.
memcheck:                       ; (and put the byte at $7FF0 back as it was)
        lda $7FF0
        sta tmp
        lda #$55
        sta $7FF0
        cmp $7FF0
        bne @no
        lda #$AA
        sta $7FF0
        cmp $7FF0
        bne @no
        lda tmp
        sta $7FF0
        rts
@no:    ldx #0
@d:     lda mc_dl, x
        sta $0600, x
        inx
        cpx #9
        bne @d
        ldx #0
@t:     lda mc_text, x
        sec
        sbc #$20
        sta $0640, x
        inx
        cpx #40
        bne @t
        lda #$E0
        sta CHBASE
        lda #2
        sta CHACTL
        lda #0
        sta COLBK
        sta COLPF2
        lda #$0E
        sta COLPF1
@v:     lda VCOUNT
        cmp #124
        bcc @v
        lda #$00
        sta DLISTL
        lda #$06
        sta DLISTH
        lda #$22
        sta DMACTL
@h:     jmp @h
mc_dl:  .byte $70, $70, $70, $42, $40, $06, $41, $00, $06
mc_text: .byte " POKEYRESET NEEDS 32K OF MEMORY OR MORE "

wait_release:
        lda CONSOL
        and #7
        cmp #7
        bne wait_release
        ldx #6                  ; about 6 frames of debounce
@f:     lda VCOUNT
        bne @f
@g:     lda VCOUNT
        beq @g
        dex
        bne @f
        rts

; ---------------------------------------------------------------- machine
detect:
        lda PAL
        and #$0E
        beq @pal
        lda #0
        sta ispal
        lda #126                ; NTSC: last start line 252 of 262
        sta vlimit
        bne @m
@pal:   lda #1
        sta ispal
        lda #151                ; PAL: last start line 302 of 312
        sta vlimit
@m:     lda PBCTL               ; port B direction: inputs on the 400/800, outputs on XL/XE
        pha
        and #$FB
        sta PBCTL
        lda PORTB
        sta ddrb
        pla
        sta PBCTL
        lda #0
        ldx ddrb
        beq @old
        lda #1
@old:   sta isxl
        rts

; ---------------------------------------------------------------- poly17 (as MAME's pokey.cpp and tools/pokeymodel.py)
; state starts all ones; polytab[p] = RANDOM after p+1 steps = bits 8-15
make_poly:
        jsr lfsr_reset
        lda #<polytab
        sta ptr2
        lda #>polytab
        sta ptr2 + 1
        lda #<300
        sta tmp2
        lda #>300
        sta j
@l:     jsr lstep
        lda lb1
        ldy #0
        sta (ptr2), y
        inc ptr2
        bne @n
        inc ptr2 + 1
@n:     lda tmp2
        bne @d
        dec j
@d:     dec tmp2
        lda tmp2
        ora j
        bne @l
        rts

lfsr_reset:
        lda #$FF
        sta lb0
        sta lb1
        lda #1
        sta lb2
        rts

lstep:  lda lb1                 ; in8 = bit 8 xor bit 13
        sta tmp
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        eor tmp
        and #1
        sta in8
        lda lb0                 ; in0 = bit 0
        and #1
        sta in0
        lsr lb2                 ; shift right 17 bits
        ror lb1
        ror lb0
        lda in8                 ; bit 7 = in8
        lsr a
        lda lb0
        and #$7F
        bcc @c
        ora #$80
@c:     sta lb0
        lda in0                 ; bit 16 = in0
        sta lb2
        rts

; ---------------------------------------------------------------- display
setup_display:
        ; full screen: 24 blank lines, 24 text lines
        ldx #0
        lda #$70
        sta DL_FULL, x
        inx
        sta DL_FULL, x
        inx
        sta DL_FULL, x
        inx
        lda #$42
        sta DL_FULL, x
        inx
        lda #<SCREEN
        sta DL_FULL, x
        inx
        lda #>SCREEN
        sta DL_FULL, x
        inx
        lda #$02
@t:     sta DL_FULL, x
        inx
        cpx #29
        bne @t
        lda #$41
        sta DL_FULL, x
        inx
        lda #<DL_FULL
        sta DL_FULL, x
        inx
        lda #>DL_FULL
        sta DL_FULL, x
        ; status: 8 blank lines, 2 text lines, then nothing but refresh until the next frame
        lda #$70
        sta DL_STAT
        lda #$42
        sta DL_STAT + 1
        lda #<STATBUF
        sta DL_STAT + 2
        lda #>STATBUF
        sta DL_STAT + 3
        lda #$02
        sta DL_STAT + 4
        lda #$41
        sta DL_STAT + 5
        lda #<DL_STAT
        sta DL_STAT + 6
        lda #>DL_STAT
        sta DL_STAT + 7
        rts

wait_vblank:
@w:     lda VCOUNT
        cmp #124
        bcc @w
        rts

show_full:
        jsr wait_vblank
        lda #<DL_FULL
        sta DLISTL
        lda #>DL_FULL
        sta DLISTH
        lda #$22
        sta DMACTL
        rts

show_status:
        ldx #79
        lda #0
        sta inv
@c:     sta STATBUF, x
        dex
        bpl @c
        jsr wait_vblank
        lda #>FONT              ; green on near-black, the program's own characters
        sta CHBASE
        lda #2
        sta CHACTL
        lda #HUE_GREEN
        sta COLBK
        sta COLPF2
        lda #HUE_GREEN | $0C
        sta COLPF1
        lda #<DL_STAT
        sta DLISTL
        lda #>DL_STAT
        sta DLISTH
        lda #$22
        sta DMACTL
        rts

; wait until the beam is past the status lines and far enough from the end of the frame
gate:   lda VCOUNT
        cmp #VC_FIRST
        bcc gate
        cmp vlimit
        bcs gate
        rts

clear_screen:                   ; 960 bytes; the display list follows at DL_FULL
        lda #0
        tax
@c:     sta SCREEN, x
        sta SCREEN + 256, x
        sta SCREEN + 512, x
        cpx #192
        bcs @n
        sta SCREEN + 768, x
@n:     inx
        bne @c
        rts

; ---------------------------------------------------------------- text output
; puts: A/X = zero-terminated ASCII string; writes at ptr and advances it
puts:   sta sptr
        stx sptr + 1
        ldy #0
@l:     lda (sptr), y
        beq @e
        jsr putc
        iny
        bne @l
@e:     rts

; puts_inline: print the zero-terminated string that follows the JSR, return after it
; print_inline: after the JSR, the screen address (2 bytes) and the text, 0; X preserved
print_inline:
        pla
        sta sptr
        pla
        sta sptr + 1
        ldy #1
        lda (sptr), y
        sta ptr
        iny
        lda (sptr), y
        sta ptr + 1
        bne pi_text             ; always (the address is never in page 0)
puts_inline:
        pla
        sta sptr
        pla
        sta sptr + 1
        ldy #0
pi_text:
        iny
@l:     lda (sptr), y
        beq @e
        jsr putc
        iny
        bne @l
@e:     tya
        clc
        adc sptr
        sta sptr
        lda #0
        adc sptr + 1
        pha
        lda sptr
        pha
        rts

; putc: one ASCII character at ptr, advance ptr (Y preserved)
putc:   sty tmp2
        cmp #$20
        bcc @lo
        cmp #$60
        bcs @st
        sec
        sbc #$20
        jmp @st
@lo:    clc
        adc #$40
@st:    ora inv
        ldy #0
        sta (ptr), y
        inc ptr
        bne @x
        inc ptr + 1
@x:     ldy tmp2
        rts

puthex: pha
        lsr a
        lsr a
        lsr a
        lsr a
        jsr @n
        pla
        and #$0F
@n:     cmp #10
        bcc @d
        adc #6                  ; carry set: +7
@d:     adc #'0'
        jmp putc

space:  lda #' '
        jmp putc

; putdec: num (32-bit) in decimal, right-aligned in A characters (1-10)
putdec: sta tmp
        ldx #0                  ; digit index 0-9 into decbuf
@p:     ldy #'0'
@s:     lda num                 ; num -= pow10[x] while it fits
        sec
        sbc pow0, x
        sta dt0
        lda num + 1
        sbc pow1, x
        sta dt1
        lda num + 2
        sbc pow2, x
        sta dt2
        lda num + 3
        sbc pow3, x
        bcc @nx
        sta num + 3
        lda dt2
        sta num + 2
        lda dt1
        sta num + 1
        lda dt0
        sta num
        iny
        bne @s
@nx:    tya
        sta decbuf, x
        inx
        cpx #10
        bne @p
        ldx #0                  ; leading zeros to spaces
@z:     lda decbuf, x
        cmp #'0'
        bne @o
        cpx #9
        beq @o
        lda #' '
        sta decbuf, x
        inx
        bne @z
@o:     lda #10                 ; print the last tmp characters
        sec
        sbc tmp
        tax
@w:     lda decbuf, x
        jsr putc
        inx
        cpx #10
        bne @w
        rts

; putdec_a: A (0-255) in decimal, right-aligned in X characters
putdec_a:
        sta num
        lda #0
        sta num + 1
        sta num + 2
        sta num + 3
        txa
        jmp putdec

; putdec_l: num in decimal, left-aligned (no padding)
putdec_l:
        lda #10
        jsr putdec_buf
        ldx #0
@f:     lda decbuf, x
        cmp #' '
        bne @w
        inx
        bne @f
@w:     lda decbuf, x
        jsr putc
        inx
        cpx #10
        bne @w
        rts
putdec_buf:                     ; fill decbuf without printing
        lda ptr
        pha
        lda ptr + 1
        pha
        lda #<scratch_line
        sta ptr
        lda #>scratch_line
        sta ptr + 1
        lda #10
        jsr putdec
        pla
        sta ptr + 1
        pla
        sta ptr
        rts

; putsd: signed byte A as -N, +N or 0
putsd:  sta tmp
        cmp #0
        beq @z
        bmi @neg
        lda #'+'
        jsr putc
        lda tmp
        ldx #1
        jmp @num
@neg:   lda #'-'
        jsr putc
        lda #0
        sec
        sbc tmp
@num:   sta num
        lda #0
        sta num + 1
        sta num + 2
        sta num + 3
        jmp putdec_l
@z:     lda #'0'
        jmp putc

; ---------------------------------------------------------------- Mode A: sweep
do_sweep:
        jsr show_status
        lda #<STATBUF
        sta ptr
        lda #>STATBUF
        sta ptr + 1
        jsr status_sweep
        lda #0
        sta si
@k:     ldx si
        lda sw_back_p, x
        PATCH sw_jp, sw_sledp_end
        ldx si
        lda sw_back_g, x
        PATCH sw_jg, sw_sledg_end
        ldx si
        lda sw_back_k, x
        PATCH sw_jk, sw_sledk_end
        lda #0
        sta n1
        sta n2
        sta nx
        lda #64
        sta cnt
@r:     jsr gate
        jsr sw_trial
        ldx n1
        bne @c1
        sta v1
        inc n1
        bne @nxt
@c1:    cmp v1
        bne @c2
        inc n1
        bne @nxt
@c2:    ldx n2
        bne @c3
        sta v2
        inc n2
        bne @nxt
@c3:    cmp v2
        bne @c4
        inc n2
        bne @nxt
@c4:    inc nx
@nxt:   dec cnt
        bne @r
        ldx si
        lda v1
        sta sv1, x
        lda n1
        sta sn1, x
        lda v2
        sta sv2, x
        lda n2
        sta sn2, x
        lda nx
        sta snx, x
        jsr scan_progress       ; progress bar (ui.s)
        inc si
        lda si
        cmp #SW_COUNT
        beq @done
        jmp @k
@done:  rts

; one sweep trial: returns RANDOM in A. Timed code: tools/timing.py checks these bytes.
sw_trial:
        inc WSYNC
        inc WSYNC
sw_jp:  jmp sw_sledp_end
        .res SLED_P, $C9
sw_sledp_end:
        .byte $C5, $EA
        lda #0
        sta SKCTL
sw_jg:  jmp sw_sledg_end
        .res SLED_G, $C9
sw_sledg_end:
        .byte $C5, $EA
        lda #7
        sta SKCTL
sw_jk:  jmp sw_sledk_end
        .res SLED_K, $C9
sw_sledk_end:
        .byte $C5, $EA
        lda RANDOM
        rts

; Battlezone trials: Y, X, A = RANDOM at 42, 96, 219 (bza) or 221 (bzb)
.macro BZTRIAL pre
.ident(.concat(pre, "_trial")):
        inc WSYNC
        inc WSYNC
.ident(.concat(pre, "_jp")):
        jmp .ident(.concat(pre, "_sledp_end"))
        .res BZSLED_P, $C9
.ident(.concat(pre, "_sledp_end")):
        .byte $C5, $EA
        lda #0
        sta SKCTL
.ident(.concat(pre, "_jg")):
        jmp .ident(.concat(pre, "_sledg_end"))
        .res BZSLED_G, $C9
.ident(.concat(pre, "_sledg_end")):
        .byte $C5, $EA
        lda #7
        sta SKCTL
.ident(.concat(pre, "_j1")):
        jmp .ident(.concat(pre, "_sled1_end"))
        .res BZSLED_1, $C9
.ident(.concat(pre, "_sled1_end")):
        .byte $C5, $EA
        ldy RANDOM
.ident(.concat(pre, "_j2")):
        jmp .ident(.concat(pre, "_sled2_end"))
        .res BZSLED_2, $C9
.ident(.concat(pre, "_sled2_end")):
        .byte $C5, $EA
        ldx RANDOM
.ident(.concat(pre, "_j3")):
        jmp .ident(.concat(pre, "_sled3_end"))
        .res BZSLED_3, $C9
.ident(.concat(pre, "_sled3_end")):
        .byte $C5, $EA
        lda RANDOM
        rts
.endmacro

        BZTRIAL "bza"
        BZTRIAL "bzb"

; ---------------------------------------------------------------- Mode B: Battlezone
do_bz:
        lda bz_back_219
        PATCH bza_jp, bza_sledp_end
        lda bz_back_219 + 1
        PATCH bza_jg, bza_sledg_end
        lda bz_back_219 + 2
        PATCH bza_j1, bza_sled1_end
        lda bz_back_219 + 3
        PATCH bza_j2, bza_sled2_end
        lda bz_back_219 + 4
        PATCH bza_j3, bza_sled3_end
        lda bz_back_221
        PATCH bzb_jp, bzb_sledp_end
        lda bz_back_221 + 1
        PATCH bzb_jg, bzb_sledg_end
        lda bz_back_221 + 2
        PATCH bzb_j1, bzb_sled1_end
        lda bz_back_221 + 3
        PATCH bzb_j2, bzb_sled2_end
        lda bz_back_221 + 4
        PATCH bzb_j3, bzb_sled3_end
        lda #0
        sta nent
        ldx #3
@z:     sta tr, x
        sta oth, x
        dex
        bpl @z
        jsr minutes_clear       ; per-minute counts (ui.s)
        jsr show_status
        jsr status_deep
@loop:  jsr gate
        lda tr
        and #1
        sta c3v
        bne @a
        jsr bzb_trial
        jmp @got
@a:     jsr bza_trial
@got:   sta r3v
        stx r2v
        sty r1v
        jsr tally
        jsr minute_tick         ; count video frames: which minute of the deep scan this is
        lda CONSOL              ; START stops early (checked after every trial, outside the
        and #1                  ; timed code, so a short press is caught)
        beq @stop1
        inc tr
        bne @loop
        inc tr + 1
        bne @t2
        inc tr + 2
@t2:    jsr show_trials
        lda CONSOL              ; START stops early (SELECT and OPTION do nothing)
        and #1
        beq @stop
        lda tr + 2
        cmp #$10                ; 1,048,576 = $100000
        bne @loop
        lda #1
        sta dfull
        rts
@stop1: inc tr                  ; this trial was counted: count it in tr too
        bne @stop
        inc tr + 1
        bne @stop
        inc tr + 2
@stop:  lda #0
        sta dfull
        jmp wait_release

show_trials:
        jsr deep_progress
        lda #<(STATBUF + 19)
        sta ptr
        lda #>(STATBUF + 19)
        sta ptr + 1
        ldx #3
@c:     lda tr, x
        sta num, x
        dex
        bpl @c
        lda #8
        jmp putdec

tally:  ldx #0
@s:     cpx nent
        beq @new
        lda e_r1, x
        cmp r1v
        bne @n
        lda e_r2, x
        cmp r2v
        bne @n
        lda e_r3, x
        cmp r3v
        bne @n
        lda e_c, x
        cmp c3v
        bne @n
        inc e_n0, x
        bne @d
        inc e_n1, x
        bne @d
        inc e_n2, x
        bne @d
        inc e_n3, x
@d:     jmp pm_inc              ; and in this minute's column (ui.s)
@n:     inx
        bne @s
@new:   cpx #MAXENT
        beq @oth
        lda r1v
        sta e_r1, x
        lda r2v
        sta e_r2, x
        lda r3v
        sta e_r3, x
        lda c3v
        sta e_c, x
        lda #1
        sta e_n0, x
        lda #0
        sta e_n1, x
        sta e_n2, x
        sta e_n3, x
        txa
        sta e_id, x
        inc nent
        jmp pm_inc
@oth:   inc oth                 ; not kept: no per-minute count
        bne @o
        inc oth + 1
        bne @o
        inc oth + 2
@o:     rts

; ---------------------------------------------------------------- analysis (same rules as pokeymodel.py --sweep)
analyse:
        lda #<(STATBUF + 40)
        sta ptr
        lda #>(STATBUF + 40)
        sta ptr + 1
        STR "ANALYSING (UP TO 10 SECONDS)          "
        ; main value = the more frequent of the two kept; sv1/sn1 main, sv2/sn2 alternative
        ldx #0
        stx steady
        stx varied
@m:     lda sn2, x
        cmp sn1, x
        bcc @k
        beq @k
        lda sv1, x
        ldy sv2, x
        sta sv2, x
        tya
        sta sv1, x
        lda sn1, x
        ldy sn2, x
        sta sn2, x
        tya
        sta sn1, x
@k:     lda sn1, x
        cmp #64
        bne @v
        inc steady
        bne @nx
@v:     inc varied
@nx:    inx
        cpx #SW_COUNT
        bne @m
        ; best offset d in -16..+16: count clocks whose main value = poly(k + d)
        lda #0
        sta bestm
        lda #$F0                ; -16
        sta dval
@d:     jsr set_ptr2_d
        ldy #0
        sty m
@c:     lda sv1, y
        cmp (ptr2), y
        bne @c2
        inc m
@c2:    iny
        cpy #SW_COUNT
        bne @c
        lda m
        cmp bestm
        bcc @c3
        beq @c3
        sta bestm
        lda dval
        sta bestd
@c3:    inc dval
        lda dval
        cmp #17
        bne @d
        ; classify
        lda bestm
        cmp #229                ; 95% of 241
        bcc @notoff
        ; edge: a varied clock whose other value is poly(k + d + 1) or poly(k + d - 1)
        lda #$80
        sta edgelo              ; $80 = none
        lda bestd
        clc
        adc #1
        sta dval
        jsr set_ptr2_d
        ldy #0
@e1:    lda sn2, y
        beq @e1n
        lda sv2, y
        cmp (ptr2), y
        bne @e1n
        lda bestd
        sta edgelo
@e1n:   iny
        cpy #SW_COUNT
        bne @e1
        lda bestd
        sec
        sbc #1
        sta dval
        jsr set_ptr2_d
        ldy #0
@e2:    lda sn2, y
        beq @e2n
        lda sv2, y
        cmp (ptr2), y
        bne @e2n
        lda dval
        sta edgelo
@e2n:   iny
        cpy #SW_COUNT
        bne @e2
        lda edgelo
        cmp #$80
        beq @noedge
        lda #C_EDGE
        sta class
        jmp @danger
@noedge:
        lda bestd
        bne @off
        lda #C_EXACT
        sta class
        jmp @danger
@off:   lda #C_OFF
        sta class
        jmp @danger
@notoff:
        ldx #31                 ; count distinct values: an emulator that holds RANDOM between
        lda #0                  ; updates gives a few; a real chip a new byte almost every clock
@z:     sta seen, x
        dex
        bpl @z
        sta lagn
        tay
@l:     lda sv1, y
        and #7
        tax
        lda bitmask, x
        sta tmp
        lda sv1, y
        lsr a
        lsr a
        lsr a
        tax
        lda seen, x
        and tmp
        bne @l2
        lda seen, x
        ora tmp
        sta seen, x
        inc lagn
@l2:    iny
        cpy #SW_COUNT
        bne @l
        lda lagn
        cmp #41
        bcs @free
        lda #C_LAG
        sta class
        jmp @danger
@free:  lda varied              ; most clocks vary: the reset does not reset the poly
        cmp #121
        bcc @state
        lda #C_FREE
        sta class
        jmp @danger
@state: jsr state_search
        bcs @nofit
        lda #C_STATE
        sta class
        jmp @danger
@nofit: lda #C_NOFIT
        sta class
@danger:
        jsr timing_check
        ; from the sweep itself: angle read at 96, halving read at 221. Battlezone (ROBCHK) reads
        ; the halving bit at 221 on every start with INTCT bit 6 set and the angle nibble 1-15, the
        ; only starts that can give TEMP1=$88; its read at 219 happens only with bit 6 clear.
        lda #0
        sta danger
        lda sv1 + 76
        and #$0F
        cmp #3
        bne @sometimes
        lda sv1 + 201
        and #1
        beq @sometimes
        lda #2
        sta danger
        jmp @crc
@sometimes:                     ; any combination with an alternative value
        lda sv1 + 76
        sta angle_opt_v
        lda sv2 + 76
        sta angle_opt_v + 1
        lda #1
        sta angle_opt_n
        sta halve_opt_n
        lda sn2 + 76
        sta angle_opt_n + 1
        lda sv1 + 201
        sta halve_opt_v
        lda sv2 + 201
        sta halve_opt_v + 1
        lda sn2 + 201
        sta halve_opt_n + 1
        ldx #0
@a1:    lda angle_opt_n, x      ; angle candidates: main and (if seen) alternative at clock 96
        beq @a1n
        ldy #0
@h1:    lda halve_opt_n, y
        beq @h1n
        lda angle_opt_v, x
        and #$0F
        cmp #3
        bne @h1n
        lda halve_opt_v, y
        and #1
        beq @h1n
        lda #1
        sta danger
@h1n:   iny
        cpy #2
        bne @h1
@a1n:   inx
        cpx #2
        bne @a1
@crc:   ; sweep codes: CRC-16/CCITT of the main values, and of (count, alternative, alt count)
        jsr crc_init
        ldx #0
@cv:    lda sv1, x
        jsr crc_byte
        inx
        cpx #SW_COUNT
        bne @cv
        lda crc
        sta crcv
        lda crc + 1
        sta crcv + 1
        jsr crc_init
        ldx #0
@cn:    lda sn1, x
        jsr crc_byte
        lda sn2, x
        beq @cz
        lda sv2, x
@cz:    jsr crc_byte
        lda sn2, x
        jsr crc_byte
        inx
        cpx #SW_COUNT
        bne @cn
        lda crc
        sta crcn
        lda crc + 1
        sta crcn + 1
        rts

; options for the "sometimes" test (filled from the sweep): main and alternative at 96 and 221
angle_opt_v = opts
angle_opt_n = opts + 2
halve_opt_v = opts + 4
halve_opt_n = opts + 6

;---------------------------------------------------------------- self-checks (v1.2)
; timing_check: for a fixed-offset, edge or no-fit result, the best offset in each refresh group
; of the sweep (clocks with the same number of refresh cycles between the SKCTL=7 write and the
; read; grp_len and NGRP come from tools/timing.py gen). If the chip has one fixed offset, the
; same offset should fit every group. A group that another offset fits better points to the
; program's cycle timing in that group, not to the chip. tcheck: 0 not possible (no fixed offset
; to check), 1 OK, 2 SPLIT (tgrp = first such group, toff = its best offset, $80 if no offset
; from -16 to +16 fits more than half its clocks: with 33 offsets tried, a few chance matches
; are expected and say nothing). A group the result's offset fits nowhere is always SPLIT.
timing_check:
        lda #0
        sta tcheck
        lda class               ; fixed offset (0, 1), edge (2) or no fit (6)
        cmp #C_NOFIT
        beq @t
        cmp #C_EDGE + 1
        bcc @t
        rts
@t:     ldx bestd               ; the offsets this result allows: bestd, or edgelo and edgelo + 1
        ldy #0
        cmp #C_EDGE
        bne @a
        ldx edgelo
        iny
@a:     stx alo
        sty tmp
        txa
        clc
        adc tmp
        sta ahi
        ldx #NGRP - 1
        lda #0
@z:     sta gbm, x
        sta gam, x
        dex
        bpl @z
        lda #$F0                ; -16
        sta dval
@d:     jsr set_ptr2_d
        ldx #0
        stx gcur
        lda grp_len
        sta glen
        ldy #0
@c:     lda sv1, y
        cmp (ptr2), y
        bne @n
        inc gcur
@n:     dec glen
        bne @nx
        lda gcur                ; end of group X: best so far, and best at an allowed offset
        cmp gbm, x
        bcc @s
        beq @s
        sta gbm, x
        lda dval
        sta gbd, x
@s:     lda dval
        cmp alo
        beq @al
        cmp ahi
        bne @s2
@al:    lda gcur
        cmp gam, x
        bcc @s2
        sta gam, x
@s2:    inx
        lda grp_len, x
        sta glen
        lda #0
        sta gcur
@nx:    iny
        cpy #SW_COUNT
        bne @c
        inc dval
        lda dval
        cmp #17
        bne @d
        lda #1
        sta tcheck
        ldx #0
@v:     lda gam, x              ; OK: an allowed offset fits some clock of this group, and at
        beq @sp                 ; least as well as any offset
        cmp gbm, x
        bcs @ok
@sp:    lda grp_len, x          ; SPLIT: the best offset, if it fits more than half the group
        lsr a                   ; (best > length / 2, rounded down); else $80, no fit
        cmp gbm, x
        lda #$80
        bcs @nf
        lda gbd, x
@nf:    sta toff
        stx tgrp
        lda #2
        sta tcheck
        rts
@ok:    inx
        cpx #NGRP
        bne @v
        rts

; nine_check: RANDOM in 9-bit mode (AUDCTL bit 7), read once a scan line (STA WSYNC + LDA
; RANDOM), with display DMA off. The Altirra Hardware Reference Manual (2026-01-02 edition,
; section 5.5, "9/17-bit noise generator") gives part of that sequence as 00 DF EE 16 B9; this
; check is written independently. The 9-bit poly has period 511, prime to 114, so reads one
; line apart step through all its phases. The reads are taken only on scan lines 8 to 234 of
; each frame (NINE_N reads from VCOUNT 4), well clear of vertical blank (from line 248), so the
; check does not depend on how WSYNC behaves there (MAME 0.285 does not release WSYNC on lines
; 248 and later). Over NINE_FRAMES consecutive frames those reads cover every phase on NTSC
; (262 lines) and PAL (312 lines): tools/timing.py check proves the timing and the coverage.
; nine: 1 OK, 2 NOT SEEN (information only: the verdict does not use it).
NINE_N      = 224               ; reads per frame
NINE_FRAMES = 12
nine_check:
        jsr wait_vblank
        lda #0                  ; no display DMA: every read on the same cycle of its line
        sta DMACTL
        lda #$80
        sta AUDCTL
        lda #2
        sta nine
        lda #NINE_FRAMES
        sta n9c
n9_frame:
        lda VCOUNT              ; wait for lines 8-9
        cmp #4
        bne n9_frame
        lda #0
        sta n9m
        lda #NINE_N
        sta n9k
n9_align:
        sta WSYNC               ; the first read comes on the line after this one ends
n9_top: sta WSYNC               ; timed loop (tools/timing.py check): one read a line
n9_rd:  lda RANDOM
        ldx n9m
        cmp pat9, x
        beq n9_hit
        ldx #0                  ; no match: start again (only the first byte is $00)
        cmp #0
        bne n9_set
        inx
n9_set: stx n9m
        dec n9k
        bne n9_top
        beq n9_next
n9_hit: inx
        stx n9m
        cpx #5
        beq n9_ok
        dec n9k
        bne n9_top
n9_next:
        dec n9c
        bne n9_frame
        beq n9_done
n9_ok:  lda #1
        sta nine
n9_done:
        lda #0
        sta AUDCTL
        jsr wait_vblank
        lda #$22                ; the status display, as show_status left it
        sta DMACTL
        rts

pat9:   .byte $00, $DF, $EE, $16, $B9

set_ptr2_d:                     ; ptr2 = polytab + SW_FIRST + dval (signed)
        lda dval
        clc
        adc #<(polytab + SW_FIRST)
        sta ptr2
        lda dval
        and #$80
        beq @p
        lda #$FF
@p:     adc #>(polytab + SW_FIRST)
        sta ptr2 + 1
        rts

crc_init:
        lda #$FF
        sta crc
        sta crc + 1
        rts
crc_byte:                       ; CRC-16/CCITT-FALSE, poly $1021
        eor crc + 1
        sta crc + 1
        ldy #8
@b:     asl crc
        rol crc + 1
        bcc @n
        lda crc + 1
        eor #$10
        sta crc + 1
        lda crc
        eor #$21
        sta crc
@n:     dey
        bne @b
        rts

; walk all 131071 poly positions for a start state whose sequence matches the sweep
; (main values at clocks 20-40 exactly, then at least 229 of 241). C clear if found.
state_search:
        jsr lfsr_reset
        lda #0
        sta pos
        sta pos + 1
        sta pos + 2
@w:     jsr lstep               ; state now = position pos
        lda lb1
        cmp sv1
        bne @adv
        jsr try_here
        bcc @found
@adv:   inc pos
        bne @chk
        inc pos + 1
        bne @chk
        inc pos + 2
@chk:   lda pos + 2             ; stop at 131071 = $1FFFF
        cmp #1
        bne @w
        lda pos + 1
        cmp #$FF
        bne @w
        lda pos
        cmp #$FF
        bne @w
        sec
        rts
@found: ; q = pos - 20 (mod 131071)
        lda pos
        sec
        sbc #SW_FIRST
        sta qpos
        lda pos + 1
        sbc #0
        sta qpos + 1
        lda pos + 2
        sbc #0
        sta qpos + 2
        bcs @ok
        lda qpos                ; + 131071
        clc
        adc #$FF
        sta qpos
        lda qpos + 1
        adc #$FF
        sta qpos + 1
        lda qpos + 2
        adc #$01
        sta qpos + 2
@ok:    clc
        rts

try_here:                       ; compare from this state on; restore the walk state after
        lda lb0
        sta keep
        lda lb1
        sta keep + 1
        lda lb2
        sta keep + 2
        lda #1
        sta m                   ; matches (clock 20 already matched)
        ldx #1
@t:     stx cand
        jsr lstep
        ldx cand
        lda lb1
        cmp sv1, x
        bne @miss
        inc m
        jmp @nx
@miss:  cpx #21                 ; the first 21 clocks must all match
        bcc @no
@nx:    inx
        cpx #SW_COUNT
        bne @t
        lda m
        cmp #229
        bcc @no
        jsr @restore
        clc
        rts
@no:    jsr @restore
        sec
        rts
@restore:
        lda keep
        sta lb0
        lda keep + 1
        sta lb1
        lda keep + 2
        sta lb2
        rts

; ---------------------------------------------------------------- results screens
draw_page:
        jsr clear_screen
        lda page
        beq draw_results
        jmp draw_raw

draw_results:
        lda #0
        sta inv
        PRINT 0, 0, .concat("DEEP SCAN RESULTS, POKEY RESET TEST ", VERSION)   ; 40 characters with "V1.2"
        SETPTR 1, 0
        jsr put_machine
        PRINT 2, 0, "SWEEP 20-260 X64:"
        lda steady
        ldx #4
        jsr putdec_a
        STR " STEADY"
        lda varied
        ldx #4
        jsr putdec_a
        STR " VARIED"
        PRINT 3, 0, "VARIED AT:"
        ldx #0
        stx j
@va:    lda sn1, x
        cmp #64
        beq @vn
        lda j
        cmp #7
        bcs @vn
        inc j
        stx didx
        jsr space
        lda didx
        clc
        adc #SW_FIRST
        sta num
        lda #0
        adc #0
        sta num + 1
        lda #0
        sta num + 2
        sta num + 3
        jsr putdec_l
        ldx didx
@vn:    inx
        cpx #SW_COUNT
        bne @va
        lda j
        bne @r4
        STR " NONE"
@r4:    PRINT 4, 0, "CLK 92-100:"
        ldx #72
        ldy #9
        jsr hexrow
        PRINT 5, 0, "CLK217-225:"
        ldx #197
        ldy #9
        jsr hexrow
        ; behaviour line, inverse
        lda #$80
        sta inv
        SETPTR 6, 0
        STR " BEHAVIOUR: "
        jsr put_class
@bm:    lda #0
        sta inv
        SETPTR 7, 0
        lda class
        cmp #C_FREE
        bne @m1
        lda varied
        ldx #3
        jsr putdec_a
        STR " OF 241 CLOCKS VARIED"
        jmp @r8
@m1:    cmp #C_LAG
        bne @m2
        lda lagn
        ldx #3
        jsr putdec_a
        STR " DISTINCT VALUES IN 241 CLOCKS"
        jmp @r8
@m2:    cmp #C_STATE
        beq @m3
        STR "MATCHES"
        lda bestm
        ldx #4
        jsr putdec_a
        STR " OF 241 AT OFFSET "
        lda bestd
        jsr putsd
        jmp @r8
@m3:    STR "MATCHES 229+ OF 241 FROM THAT STATE"
@r8:    PRINT 8, 0, "ANGLE(96) $"
        lda sv1 + 76
        jsr puthex
        STR " HALVE(219/221) $"
        lda sv1 + 199
        jsr puthex
        STR "/"
        lda sv1 + 201
        jsr puthex
        lda #$80
        sta inv
        SETPTR 9, 0
        lda danger
        cmp #2
        bne @d1
        STR " DANGEROUS: TEMP1=$88 ON BIT 6 STARTS "
        jmp @d3
@d1:    cmp #1
        bne @d2
        STR " SOMETIMES DANGEROUS (TEMP1=$88) "
        jmp @d3
@d2:    STR " NOT DANGEROUS: TEMP1(221) $"
        lda sv1 + 201
        jsr temp1_of
        jsr puthex
        jsr space
@d3:    lda #0
        sta inv
        PRINT 10, 0, "SWEEP CODES V-"
        lda crcv + 1
        jsr puthex
        lda crcv
        jsr puthex
        STR " N-"
        lda crcn + 1
        jsr puthex
        lda crcn
        jsr puthex
        ; Battlezone mode
        lda dfull
        beq @inc
        PRINT 12, 0, "BATTLEZONE MODE, TRIALS"
        ldx #3
@tc:    lda tr, x
        sta num, x
        dex
        bpl @tc
        lda #8
        jsr putdec
        jmp @hd
@inc:   lda #$80
        sta inv
        SETPTR 12, 0
        jsr put_incomplete
        lda #0
        sta inv
@hd:
        PRINT 13, 0, " R1 R2 R3 CLK    COUNT TEMP1(B6)"
        jsr sort_entries
        lda #0
        sta ent_i
        ldx #3
        lda #0
@zz:    sta n88, x
        dex
        bpl @zz
@er:    lda ent_i
        cmp nent
        bcc @ex
        jmp @eo
@ex:    ; count TEMP1=$88 entries (221 trials) in every row, show the first six
        ldx ent_i
        jsr is88
        bne @e6
        ldx ent_i
        clc
        lda n88
        adc e_n0, x
        sta n88
        lda n88 + 1
        adc e_n1, x
        sta n88 + 1
        lda n88 + 2
        adc e_n2, x
        sta n88 + 2
        lda n88 + 3
        adc e_n3, x
        sta n88 + 3
@e6:    lda ent_i
        cmp #6
        bcc @show
        jmp @enext
@show:
        ; row = 14 + ent_i
        lda ent_i
        clc
        adc #14
        jsr row_ptr
        ldx ent_i
        jsr space
        lda e_r1, x
        jsr puthex
        jsr space
        lda e_r2, x
        jsr puthex
        jsr space
        lda e_r3, x
        jsr puthex
        jsr space
        ldx ent_i
        lda e_c, x
        beq @c221
        STR "219"
        jmp @cc
@c221:  STR "221"
@cc:    ldx ent_i
        lda e_n0, x
        sta num
        lda e_n1, x
        sta num + 1
        lda e_n2, x
        sta num + 2
        lda e_n3, x
        sta num + 3
        lda #9
        jsr putdec
        STR "   "
        ldx ent_i
        lda e_r3, x
        sta r3v
        lda e_r2, x
        jsr temp1_ab
        jsr puthex
        ldx ent_i               ; marked only at 221, as counted
        jsr is88
        bne @enext
        STR " <<<"
@enext: inc ent_i
        jmp @er
@eo:    lda nent
        cmp #7
        bcc @ot
        PRINT 20, 0, "MORE TRIPLES:"
        lda nent
        sec
        sbc #6
        ldx #3
        jsr putdec_a
@ot:    lda oth
        ora oth + 1
        ora oth + 2
        beq @t88
        PRINT 20, 20, "UNKEPT:"
        ldx #2
@oc:    lda oth, x
        sta num, x
        dex
        bpl @oc
        lda #0
        sta num + 3
        lda #8
        jsr putdec
@t88:   lda #$80
        sta inv
        PRINT 21, 0, " TEMP1=$88 (SCORE CORRUPTING):"
        ldx #3
@nc:    lda n88, x
        sta num, x
        dex
        bpl @nc
        lda #8
        jsr putdec
        jsr space
        lda #0
        sta inv
        rts

; put_class: the behaviour's name at ptr (results and verdict screens)
put_class:
        lda class
        cmp #C_EXACT
        bne @b1
        STR "OFFSET 0 "
        rts
@b1:    cmp #C_OFF
        bne @b2
        lda bestd
        cmp #7
        bne @offother
        STR "ALTIRRA-LIKE +7 "
        rts
@offother:
        cmp #$FE
        bne @offnum
        STR "OFFSET -2 "
        rts
@offnum:
        STR "OFFSET "
        lda bestd
        jsr putsd
        STR " CLOCKS "
        rts
@b2:    cmp #C_EDGE
        bne @b3
        STR "EDGE "
        lda edgelo
        jsr putsd
        STR "/"
        lda edgelo
        clc
        adc #1
        jsr putsd
        STR " CLOCKS "
        rts
@b3:    cmp #C_LAG
        bne @b4
        STR "MAME-LIKE "
        rts
@b4:    cmp #C_FREE
        bne @b5
        STR "FREE-RUNNING, NO RESET "
        rts
@b5:    cmp #C_STATE
        bne @b6
        STR "OTHER START STATE "
        ldx #2
@q:     lda qpos, x
        sta num, x
        dex
        bpl @q
        lda #0
        sta num + 3
        jsr putdec_l
        jsr space
        rts
@b6:    STR "OTHER: SEE RAW DATA "
        rts

; is88: Z set if deep-scan entry X gives TEMP1=$88 at the game's halving read: a 221 trial only
; (the game reads 219 only on starts with INTCT bit 6 clear, where TEMP1=$88 cannot occur)
is88:   lda e_c, x
        bne @x                  ; 219 trial: A = 1, Z clear
        lda e_r3, x
        sta r3v
        lda e_r2, x
        jsr temp1_ab
        cmp #$88
@x:     rts

; temp1_of: A = halving read (angle from sv1+76); temp1_ab: A = angle read, r3v = halving read
temp1_of:
        sta r3v
        lda sv1 + 76
temp1_ab:
        and #$0F
        sta tmp
        lda r3v
        and #1
        beq @n
        lda #16
@n:     ora tmp
        tax
        lda temp1_tab, x
        rts

row_ptr:                        ; ptr = SCREEN + A * 40
        sta tmp
        lda #<SCREEN
        sta ptr
        lda #>SCREEN
        sta ptr + 1
        ldx tmp
        beq @d
@l:     lda ptr
        clc
        adc #40
        sta ptr
        bcc @c
        inc ptr + 1
@c:     dex
        bne @l
@d:     rts

hexrow:                         ; Y values of sv1 from index X, each " xx"
        stx didx
        sty cnt
@l:     jsr space
        ldx didx
        lda sv1, x
        jsr puthex
        inc didx
        dec cnt
        bne @l
        rts

sort_entries:                   ; by count, largest first (selection sort, at most 16)
        lda nent
        cmp #2
        bcc @x
        lda #0
        sta oi
@o:     lda oi
        sta j
        tay
        iny
@i:     cpy nent
        bcs @sw
        ldx j                   ; if count[y] > count[j] then j = y
        lda e_n3, y
        cmp e_n3, x
        bne @dec
        lda e_n2, y
        cmp e_n2, x
        bne @dec
        lda e_n1, y
        cmp e_n1, x
        bne @dec
        lda e_n0, y
        cmp e_n0, x
@dec:   beq @ni
        bcc @ni
        sty j
@ni:    iny
        jmp @i
@sw:    ldx oi
        ldy j
        jsr swap_xy
        inc oi
        lda oi
        cmp nent
        bcc @o
@x:     rts
swap_xy:
        lda e_id, x
        pha
        lda e_id, y
        sta e_id, x
        pla
        sta e_id, y
        lda e_r1, x
        pha
        lda e_r1, y
        sta e_r1, x
        pla
        sta e_r1, y
        lda e_r2, x
        pha
        lda e_r2, y
        sta e_r2, x
        pla
        sta e_r2, y
        lda e_r3, x
        pha
        lda e_r3, y
        sta e_r3, x
        pla
        sta e_r3, y
        lda e_c, x
        pha
        lda e_c, y
        sta e_c, x
        pla
        sta e_c, y
        lda e_n0, x
        pha
        lda e_n0, y
        sta e_n0, x
        pla
        sta e_n0, y
        lda e_n1, x
        pha
        lda e_n1, y
        sta e_n1, x
        pla
        sta e_n1, y
        lda e_n2, x
        pha
        lda e_n2, y
        sta e_n2, x
        pla
        sta e_n2, y
        lda e_n3, x
        pha
        lda e_n3, y
        sta e_n3, x
        pla
        sta e_n3, y
        rts

draw_raw:
        lda #0
        sta inv
        PRINT 0, 0, "RAW DATA, FOR THE CURIOUS: CLOCK 20-260"
        lda #0
        sta didx                ; sweep index
        lda #1
        sta j                   ; row
@row:   lda j
        jsr row_ptr
        lda didx
        clc
        adc #SW_FIRST
        sta num
        lda #0
        adc #0
        sta num + 1
        lda #0
        sta num + 2
        sta num + 3
        lda #3
        jsr putdec
        jsr space
        lda #18
        sta cnt
@v:     ldx didx
        cpx #SW_COUNT
        beq @rows_done
        lda sv1, x
        jsr puthex
        inc didx
        dec cnt
        bne @v
        inc j
        jmp @row
@rows_done:
        PRINT 15, 0, "VARIED CLK:MAIN/N ALT/N (* = 3RD VALUE)"
        lda #0
        sta didx
        sta m                   ; entries printed
@vl:    ldx didx
        lda sn1, x
        cmp #64
        beq @vn
        lda m
        cmp #12
        bcs @vn
        ; row 16 + m/2, column (m&1)*20
        lsr a
        clc
        adc #16
        jsr row_ptr
        lda m
        and #1
        beq @c0
        lda ptr
        clc
        adc #20
        sta ptr
        bcc @c0
        inc ptr + 1
@c0:    lda didx
        clc
        adc #SW_FIRST
        sta num
        lda #0
        adc #0
        sta num + 1
        lda #0
        sta num + 2
        sta num + 3
        lda #3
        jsr putdec
        lda #':'
        jsr putc
        ldx didx
        lda sv1, x
        jsr puthex
        lda #'/'
        jsr putc
        ldx didx
        lda sn1, x
        ldx #2
        jsr putdec_a
        jsr space
        ldx didx
        lda sv2, x
        jsr puthex
        lda #'/'
        jsr putc
        ldx didx
        lda sn2, x
        ldx #2
        jsr putdec_a
        ldx didx
        lda snx, x
        beq @ns
        lda #'*'
        jsr putc
@ns:    inc m
@vn:    inc didx
        lda didx
        cmp #SW_COUNT
        beq @vd
        jmp @vl
@vd:
        lda varied
        cmp #13
        bcc @codes
        PRINT 21, 30, "+MORE"
@codes: PRINT 22, 0, "SWEEP CODES V-"
        lda crcv + 1
        jsr puthex
        lda crcv
        jsr puthex
        STR " N-"
        lda crcn + 1
        jsr puthex
        lda crcn
        jsr puthex
        rts

        .include "ui.s"
        .include "gfx.s"
        .include "sound.s"

; ---------------------------------------------------------------- constants
        .segment "RODATA"
bitmask: .byte 1, 2, 4, 8, 16, 32, 64, 128
pow0:   .byte <1000000000 & $FF, <100000000 & $FF, <10000000 & $FF, <1000000 & $FF, <100000 & $FF
        .byte <10000 & $FF, <1000 & $FF, <100 & $FF, <10 & $FF, 1
pow1:   .byte >1000000000 & $FF, >100000000 & $FF, >10000000 & $FF, >1000000 & $FF, >100000 & $FF
        .byte >10000 & $FF, >1000 & $FF, >100 & $FF, 0, 0
pow2:   .byte ^1000000000 & $FF, ^100000000 & $FF, ^10000000 & $FF, ^1000000 & $FF, ^100000 & $FF
        .byte 0, 0, 0, 0, 0
pow3:   .byte (1000000000 >> 24) & $FF, (100000000 >> 24) & $FF, 0, 0, 0
        .byte 0, 0, 0, 0, 0
prog_end:

; ---------------------------------------------------------------- uninitialised data
        .segment "BSS"
sv1:    .res 241
sn1:    .res 241
sv2:    .res 241
sn2:    .res 241
snx:    .res 241
polytab: .res 300
e_r1:   .res MAXENT
e_r2:   .res MAXENT
e_r3:   .res MAXENT
e_c:    .res MAXENT
e_n0:   .res MAXENT
e_n1:   .res MAXENT
e_n2:   .res MAXENT
e_n3:   .res MAXENT
decbuf: .res 10
opts:   .res 12
scratch_line: .res 12
seen:   .res 32
fx0:    .res 32                 ; explosion fragments (gfx.s)
fy0:    .res 32
fx1:    .res 32
fy1:    .res 32
fvx:    .res 32
fvy:    .res 32
falive: .res 32
codebuf: .res 16                ; result code characters
codelen: .res 1                 ; 14 (quick) or 16 (combined)
dl_c0:  .res 24                 ; colours per display list interrupt
dl_c1:  .res 24
rowlum: .res 12                 ; brightness of each text row
hmodes: .res 3                  ; ANTIC mode of each headline row
e_id:   .res MAXENT             ; each triple's slot in the per-minute tables (kept through sorting)
e_m0:   .res 256                ; per minute (16) and triple slot (16): 24-bit counts
e_m1:   .res 256
e_m2:   .res 256
mtr0:   .res 16                 ; trials per minute, 24-bit
mtr1:   .res 16
mtr2:   .res 16
gbm:    .res NGRP               ; timing check, per refresh group: best count, its offset, and the
gbd:    .res NGRP               ;   best count at an offset the result allows
gam:    .res NGRP
gcur:   .res 1
glen:   .res 1
alo:    .res 1
ahi:    .res 1
tcheck: .res 1                  ; 0 not possible, 1 OK, 2 SPLIT
tgrp:   .res 1
toff:   .res 1
nine:   .res 1                  ; 9-bit check: 1 OK, 2 NOT SEEN (information only)
n9m:    .res 1                  ; 9-bit check: pattern bytes matched so far
n9c:    .res 1                  ; frames left
n9k:    .res 1                  ; reads left in this frame
