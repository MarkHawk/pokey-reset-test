; ui.s: everything the person in front of the Atari sees, around the unchanged measurement:
; the memory check, the title, the scan's status lines, the verdict screens, the result code,
; the optional pages (raw data, deep scan results) and the console keys.
;
; Display: a status list of 2 text lines during the scan (no interrupts, as before); otherwise a
; screen of 2-3 large headline rows (ANTIC modes 6/7), a 64-line hi-res graphics band (mode F,
; double buffered) and 12 text rows (mode 2), with a display list interrupt on every row for its
; colours, and the vertical blank interrupt for the band flip, colour effects and music.

; HEAD row, "TEXT": centre TEXT in headline row (mode 6/7, 20 characters)
.macro HEAD row, text
        ldx #row
        jsr head_inline
        .byte text, 0
.endmacro

        .segment "CODE"

; ---------------------------------------------------------------- start-up (after the check)
ui_init:
        ldx #0                  ; the character set to its 1K-aligned home
@f:     lda font_data, x
        sta FONT, x
        lda font_data + $100, x
        sta FONT + $100, x
        lda font_data + $200, x
        sta FONT + $200, x
        lda font_data + $300, x
        sta FONT + $300, x
        inx
        bne @f
        lda #<dli
        sta VDSLST
        lda #>dli
        sta VDSLST + 1
        lda #<vbi
        sta VVBLKI
        lda #>vbi
        sta VVBLKI + 1
        lda #0
        sta frame
        sta t50
        sta t50 + 1
        sta frm6
        sta flipreq
        sta canim
        sta m_on
        sta sfx
        sta hud
        sta deep_done
        sta inv
        lda #HUE_GREEN
        sta huec
        sta hue_now
        lda #$22
        sta dmac
        rts

; ---------------------------------------------------------------- interrupts
vbi:                            ; the OS has pushed A, X and Y
        lda dlp
        sta DLISTL
        lda dlp + 1
        sta DLISTH
        lda dmac
        sta DMACTL
        lda #>FONT
        sta CHBASE
        lda #2
        sta CHACTL
        lda flipreq
        beq @nf
        lda front
        eor #1
        sta front
        tax
        lda band_hi_t, x
        ldy #0
        sta (blms), y
        sty flipreq
@nf:    lda #0
        sta dlirow
        jsr colours
        lda hue_now
        sta COLBK
        sta COLPF2
        ora #$0C
        sta COLPF1
        lda hdc
        sta COLPF0
        inc frame
        lda ispal               ; music time: 50 ticks a second on both
        bne @tick
        inc frm6
        lda frm6
        cmp #6
        bne @tick
        lda #0
        sta frm6
        beq @out
@tick:  inc t50
        bne @t2
        inc t50 + 1
@t2:    jsr music_tick
@out:   pla
        tay
        pla
        tax
        pla
        rti

dli:    pha
        txa
        pha
        ldx dlirow
        lda dl_c0, x
        sta WSYNC
        sta COLPF0
        lda dl_c1, x
        sta COLPF1
        inc dlirow
        pla
        tax
        pla
        rti

; colours for this frame: the screen's hue, the MATCH screen's flashing, the DLI tables
colours:
        lda huec
        sta hue_now
        ora #$0E
        sta hdc
        lda canim
        beq @tab
        lda frame               ; MATCH: the headline flashes red and green
        and #16
        beq @g
        lda #HUE_RED | $08
        bne @s
@g:     lda #HUE_GREEN | $0E
@s:     sta hdc
        lda sfx                 ; and during the siren the whole screen flashes red
        cmp #1
        bne @tab
        lda frame
        and #8
        beq @tab
        lda #HUE_RED
        sta hue_now
@tab:   ldx #0
@h:     cpx hrows
        bcs @b
        lda hdc
        sta dl_c0, x
        sta dl_c1, x
        inx
        bne @h
@b:     lda hue_now             ; the band
        ora #$0C
        sta dl_c1, x
        inx
        ldy #0
@t:     lda rowlum, y           ; text rows
        ora hue_now
        sta dl_c1, x
        inx
        iny
        cpy #12
        bne @t
        rts

; ---------------------------------------------------------------- display control
; scan_prepare: nothing may disturb the measurement: interrupts off, POKEY back to the scan's
; settings (17-bit poly, every channel silent)
scan_prepare:
        lda #0
        sta NMIEN
        sta m_on
        sta sfx
        jsr snd_quiet
        lda #0
        sta AUDCTL
        sta AUDF1
        sta AUDF2
        sta AUDF3
        sta AUDF4
        rts

nmi_on: lda #0
        sta NMIEN
        jsr wait_vblank
        lda dlp
        sta DLISTL
        lda dlp + 1
        sta DLISTH
        lda #$C0                ; DLI and VBI
        sta NMIEN
        rts

wait_frame:
        lda frame
@w:     cmp frame
        beq @w
        rts

; poll_keys: A = console keys newly pressed (bit 0 START, 1 SELECT, 2 OPTION)
poll_keys:
        lda prevk
        eor #$FF
        sta gk
        lda CONSOL
        eor #7
        and #7
        tax
        and gk
        stx prevk
        rts
key_sync:
        lda CONSOL
        eor #7
        and #7
        sta prevk
        rts

; head_inline: X = headline row; the centred string follows the JSR
head_inline:
        stx gk
        pla
        sta sptr
        pla
        sta sptr + 1
        ldy #1
@len:   lda (sptr), y
        beq @l2
        iny
        bne @len
@l2:    dey
        sty gv                  ; length
        lda #20
        sec
        sbc gv
        lsr a
        sta gn
        lda gk                  ; row * 20
        asl a
        asl a
        sta gv
        asl a
        asl a
        clc
        adc gv
        adc gn
        tax
        ldy #1
@cp:    lda (sptr), y
        beq @done
        sec
        sbc #$20
        sta HEADBUF, x
        inx
        iny
        bne @cp
@done:  tya
        clc
        adc sptr
        sta sptr
        lda #0
        adc sptr + 1
        pha
        lda sptr
        pha
        rts

; blank the headline rows, the 12 text rows and the row colours
vscreen_clear:
        jsr clear_screen
        lda #0
        ldx #59
@h:     sta HEADBUF, x
        dex
        bpl @h
        ldx #11
        lda #$0A
@r:     sta rowlum, x
        dex
        bpl @r
        lda #7
        sta hmodes
        sta hmodes + 1
        lda #2
        sta hrows
        lda #0
        sta hud
        sta canim
        rts

; build DL_V: 24 blank lines, the headline rows (hmodes), the band, 12 text rows
build_vdl:
        ldx #0
        lda #$70
        sta DL_V, x
        inx
        sta DL_V, x
        inx
        lda #$F0                ; DLI: colours for the first headline row
        sta DL_V, x
        inx
        ldy #0
@h:     lda hmodes, y
        ora #$C0                ; LMS + DLI
        sta DL_V, x
        inx
        lda head_lo, y
        sta DL_V, x
        inx
        lda #>HEADBUF
        sta DL_V, x
        inx
        iny
        cpy hrows
        bne @h
        lda #$4F                ; band: LMS
        sta DL_V, x
        inx
        lda #<BAND_A
        sta DL_V, x
        inx
        txa                     ; remember where the LMS high byte is
        clc
        adc #<DL_V
        sta blms
        lda #>DL_V
        adc #0
        sta blms + 1
        lda #>BAND_A
        sta DL_V, x
        inx
        ldy #62
        lda #$0F
@b:     sta DL_V, x
        inx
        dey
        bne @b
        lda #$8F                ; last band line: DLI for the first text row
        sta DL_V, x
        inx
        lda #$C2
        sta DL_V, x
        inx
        lda #<SCREEN
        sta DL_V, x
        inx
        lda #>SCREEN
        sta DL_V, x
        inx
        ldy #11
        lda #$82
@t:     sta DL_V, x
        inx
        dey
        bne @t
        lda #$41
        sta DL_V, x
        inx
        lda #<DL_V
        sta DL_V, x
        inx
        lda #>DL_V
        sta DL_V, x
        rts

; open_vscreen: show DL_V with clear bands and interrupts on
open_vscreen:
        lda #0
        sta NMIEN
        jsr build_vdl
        lda #>BAND_A
        sta bufhi
        jsr clear_back
        lda #>BAND_B
        sta bufhi
        jsr clear_back
        lda #0
        sta front
        sta flipreq
        sta xstate
        sta boomed
        lda #<DL_V
        sta dlp
        lda #>DL_V
        sta dlp + 1
        jsr nmi_on
        jmp key_sync

; open_text: the 24-line text screen (raw data, deep scan results), VBI on, no DLI
open_text:
        lda #0
        sta NMIEN
        sta canim
        sta hrows
        lda #HUE_GREEN
        sta huec
        lda #<DL_FULL
        sta dlp
        lda #>DL_FULL
        sta dlp + 1
        jsr nmi_on
        jmp key_sync

; ---------------------------------------------------------------- title
title:
        lda #1
        sta uistate
        jsr vscreen_clear
        HEAD 0, "THE BATTLEZONE"
        HEAD 1, "BUG HUNT"
        PRINT 0, 2, "IN 1980, BATTLEZONE ARCADE MACHINES"
        PRINT 1, 2, "SOMETIMES SHOWED IMPOSSIBLE MILLION-"
        PRINT 2, 2, "POINT SCORES. EVEN ATARI COULD NEVER"
        PRINT 3, 2, "REPRODUCE IT."
        PRINT 5, 2, "YOUR ATARI HAS THE SAME POKEY CHIP."
        PRINT 6, 2, "LET'S FIND OUT IF IT'S THE CULPRIT."
        PRINT 8, 2, "THE SCAN STARTS IN 5 SECONDS"
        PRINT 9, 2, "(OR PRESS START). HANDS OFF DURING"
        PRINT 10, 2, "THE SCAN: SILENCE IS NORMAL."
        PRINT 11, 2, "POKEY RESET TEST V1.0"
        lda #$0E
        sta rowlum + 8
        lda #$06
        sta rowlum + 11
        lda #HUE_GREEN
        sta huec
        jsr open_vscreen
        lda t50
        sta t0
        lda t50 + 1
        sta t0 + 1
@l:     jsr render_scene
        lda t50                 ; ticks since the title appeared
        sec
        sbc t0
        sta gv
        lda t50 + 1
        sbc t0 + 1
        bne @go
        lda gv
        ldx #5                  ; seconds left: 5 - ticks / 50
@s:     cmp #50
        bcc @d
        sbc #50
        dex
        bne @s
        beq @go
@d:     txa
        ora #$10                ; internal code of the digit
        sta SCREEN + 8 * 40 + 21
        jsr poll_keys
        and #1
        beq @l
@go:    rts

; ---------------------------------------------------------------- scan status lines
; status_sweep / status_deep: the text of the two lines (show_status has cleared them)
status_sweep:
        lda #<(STATBUF + 2)
        sta ptr
        lda #>(STATBUF + 2)
        sta ptr + 1
        STR "SCANNING YOUR POKEY... DO NOT TOUCH"
        lda #<(STATBUF + 62)
        sta ptr
        lda #>(STATBUF + 62)
        sta ptr + 1
        STR " SILENCE IS NORMAL"
        lda #0
        jmp draw_bar

status_deep:
        lda #<(STATBUF + 2)
        sta ptr
        lda #>(STATBUF + 2)
        sta ptr + 1
        STR "DEEP SCAN  TRIAL          OF 1048576"
        lda #<(STATBUF + 62)
        sta ptr
        lda #>(STATBUF + 62)
        sta ptr + 1
        STR " START: STOP EARLY"
        lda #0
        jmp draw_bar

; sweep progress: called after each clock (si = clocks done - 1)
scan_progress:
        lda si
        clc
        adc #1                  ; steps = (si + 1) * 17 / 64, 0-64
        sta gv
        lda #0
        sta gn
        lda gv
        asl a
        rol gn
        asl a
        rol gn
        asl a
        rol gn
        asl a
        rol gn
        clc
        adc gv
        bcc @n
        inc gn
@n:     asl a                   ; / 64 = * 4 / 256
        rol gn
        asl a
        rol gn
        lda si
        jsr spin
        lda gn
        jmp draw_bar

; deep scan progress: steps = trials / 16384, 0-64
deep_progress:
        lda tr + 1
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        sta gn
        lda tr + 2
        asl a
        asl a
        clc
        adc gn
        pha
        lda tr + 1
        jsr spin
        pla
        jmp draw_bar

spin:   and #7                  ; the radar glyph in the corner
        ora #$68
        sta STATBUF
        rts

; draw_bar: A = steps 0-64: "[" 16 cells "]" and the percentage, on the second line
draw_bar:
        sta gk
        lda #'[' - $20
        sta STATBUF + 40
        lda #']' - $20
        sta STATBUF + 57
        ldx #0
        lda gk
@c:     cmp #4
        bcc @p
        ldy #$64
        sty gv
        sec
        sbc #4
        jmp @w
@p:     ora #$60
        sta gv
        lda #0
@w:     pha
        lda gv
        sta STATBUF + 41, x
        pla
        inx
        cpx #16
        bne @c
        lda #0                  ; percent = steps * 25 / 16
        sta num
        sta num + 1
        ldx #25
@m:     lda num
        clc
        adc gk
        sta num
        bcc @m2
        inc num + 1
@m2:    dex
        bne @m
@m3:    ldx #4
@d:     lsr num + 1
        ror num
        dex
        bne @d
        lda #0
        sta num + 1
        sta num + 2
        sta num + 3
        lda #<(STATBUF + 58)
        sta ptr
        lda #>(STATBUF + 58)
        sta ptr + 1
        lda #3
        jsr putdec
        lda #'%'
        jmp putc

; ---------------------------------------------------------------- verdict
decide:
.ifdef FORCE_VERDICT
        jsr force_example
.endif
        lda class
        cmp #C_LAG
        bne @m
        lda #V_EMU
        bne @s
@m:     lda danger
        beq @i
        lda #V_MATCH
        bne @s
@i:     lda class
        cmp #C_OFF + 1
        bcs @r
        lda #V_INNOCENT
        beq @s
@r:     lda #V_RARE
@s:     sta verdict
        rts

.ifdef FORCE_VERDICT
; test builds only: pretend the analysis found a typical result of the forced kind, so the
; example screens are consistent (the readings line still shows what the machine measured)
force_example:
        lda #FORCE_VERDICT
        cmp #V_INNOCENT
        bne @1
        lda #C_OFF
        sta class
        lda #1
        sta bestd
        lda #241
        sta bestm
        lda #0
        sta danger
        sta varied
        rts
@1:     cmp #V_MATCH
        bne @2
        lda #C_OFF
        sta class
        lda #$FE
        sta bestd
        lda #241
        sta bestm
        lda #2
        sta danger
        lda #0
        sta varied
        rts
@2:     cmp #V_RARE
        bne @3
        lda #C_FREE
        sta class
        lda #0
        sta danger
        lda #233
        sta varied
@3:     rts
.endif

; verdict_screen: build and open the verdict screen; play its sound if vsound is set
verdict_screen:
        jsr vscreen_clear
        lda verdict
        cmp #V_MATCH
        bne @n1
        jmp vs_match
@n1:    cmp #V_RARE
        bne @n2
        jmp vs_rare
@n2:    cmp #V_EMU
        bne @n3
        jmp vs_emu
@n3:    ; INNOCENT
        HEAD 0, "YOUR POKEY IS"
        HEAD 1, "INNOCENT"
        PRINT 0, 0, "THANK YOU! THIS RESULT STILL MATTERS:"
        PRINT 1, 0, "PLEASE POST IT."
        lda #3
        jsr put_code_rows
        PRINT 7, 0, "POST THE CODE + A PHOTO OF THIS SCREEN:"
        PRINT 8, 0, "GITHUB.COM/MARKHAWK/POKEY-RESET-TEST"
        lda #HUE_GREEN
        sta huec
        jmp vs_open

vs_match:
        lda #6
        sta hmodes + 1
        sta hmodes + 2
        lda #3
        sta hrows
        HEAD 0, "!!! MATCH !!!"
        HEAD 1, "YOUR POKEY HAS THE"
        HEAD 2, "BATTLEZONE TRAIT"
        PRINT 0, 0, "ON A BATTLEZONE BOARD THIS CHIP COULD"
        PRINT 1, 0, "CORRUPT THE SCORE AT GAME START. YOU MAY"
        PRINT 2, 0, "HAVE FOUND THE CAUSE OF A DECADES-OLD"
        PRINT 3, 0, "MYSTERY. YOUR ATARI IS FINE: THIS ONLY"
        PRINT 4, 0, "MATTERS TO BATTLEZONE."
        PRINT 5, 0, "PLEASE PHOTOGRAPH THIS SCREEN, POST IT!"
        lda #$0E
        sta rowlum + 5
        lda #6
        jsr put_code_rows
        PRINT 9, 0, "GITHUB.COM/MARKHAWK/POKEY-RESET-TEST"
        lda #HUE_GREEN
        sta huec
        lda #1
        sta canim
        sta hud
        jmp vs_open

vs_rare:
        HEAD 0, "RARE CHIP!"
        HEAD 1, "PLEASE POST IT!"
        PRINT 0, 0, "WE HAVEN'T SEEN THIS ONE. IT DOESN'T"
        PRINT 1, 0, "MATCH BATTLEZONE'S TRAIT, BUT IT SHOWS"
        PRINT 2, 0, "HOW REAL POKEY CHIPS DIFFER. THANK YOU!"
        lda #4
        jsr put_code_rows
        PRINT 8, 0, "POST THE CODE + A PHOTO OF THIS SCREEN:"
        PRINT 9, 0, "GITHUB.COM/MARKHAWK/POKEY-RESET-TEST"
        ldx ispal
        lda hue_amber, x
        sta huec
        jmp vs_open

vs_emu:
        HEAD 0, "EMULATOR"
        HEAD 1, "DETECTED"
        PRINT 0, 0, "REAL HARDWARE NEEDED FOR THIS ONE. NO"
        PRINT 1, 0, "CHEATING! THIS EMULATOR'S POKEY HOLDS"
        PRINT 2, 0, "RANDOM BETWEEN UPDATES, SO A SCAN CAN'T"
        PRINT 3, 0, "SEE THE CHIP'S CLOCK-BY-CLOCK SEQUENCE."
        lda #4
        jsr put_code_rows
        PRINT 7, 0, "EMULATOR AUTHORS: COMPARE THIS CODE."
        PRINT 9, 0, "GITHUB.COM/MARKHAWK/POKEY-RESET-TEST"
        lda #HUE_GREEN
        sta huec
        ; fall through

vs_open:
        PRINT 10, 0, "START: DEEP SCAN (7 MIN)  OPTION: TUNE"
        PRINT 11, 0, "SELECT: RAW DATA (FOR THE CURIOUS)"
        lda #$06
        sta rowlum + 10
        sta rowlum + 11
        jsr open_vscreen
        lda #3
        sta uistate
        lda vsound
        beq @x
        lda #0
        sta vsound
        jmp verdict_sound
@x:     rts

verdict_sound:
        jsr sound_init
        lda verdict
        cmp #V_MATCH
        bne @n
        jmp start_alarm
@n:     cmp #V_EMU
        bne @s
        lda #SONG_OOPS
        jmp play_song
@s:     lda #SONG_STING
        jmp play_song

; OPTION: the tune again
replay_tune:
        jsr sound_init
        lda verdict
        cmp #V_MATCH
        bne @n
        lda #SONG_LONG
        jmp play_song
@n:     cmp #V_EMU
        bne @s
        lda #SONG_OOPS
        jmp play_song
@s:     lda #SONG_STING
        jmp play_song

; put_code_rows: A = first row: code, readings, behaviour and machine (3 rows, highlighted)
put_code_rows:
        sta gi
        tax
        lda #$0E
        sta rowlum, x
        sta rowlum + 1, x
        txa
        jsr row_ptr
        STR "RESULT CODE  "
        ldx #0
@c:     cpx #5
        beq @dash
        cpx #10
        bne @ch
@dash:  stx gk
        lda #'-'
        jsr putc
        ldx gk
@ch:    lda codebuf, x
        stx gk
        jsr putc
        ldx gk
        inx
        cpx #14
        bne @c
        lda gi
        clc
        adc #1
        jsr row_ptr
        jsr put_readings
        lda gi
        clc
        adc #2
        jsr row_ptr
        jsr put_class
        jsr space
        jmp put_machine

; "94:B3 95:6C 96:EC 219:A3 221:E8 VAR:178"
put_readings:
        ldx #0
@l:     stx gk
        lda rd_clk_lo, x
        sta num
        lda rd_clk_hi, x
        sta num + 1
        lda #0
        sta num + 2
        sta num + 3
        jsr putdec_l
        lda #':'
        jsr putc
        ldx gk
        ldy rd_idx, x
        lda sv1, y
        jsr puthex
        jsr space
        ldx gk
        inx
        cpx #5
        bne @l
        STR "VAR:"
        lda varied
        sta num
        lda #0
        sta num + 1
        sta num + 2
        sta num + 3
        jmp putdec_l

put_machine:
        lda ispal
        beq @n
        STR "PAL "
        jmp @m
@n:     STR "NTSC "
@m:     lda isxl
        beq @o
        STR "XL/XE"
        rts
@o:     STR "400/800"
        rts

; ---------------------------------------------------------------- the flow after the sweep
; main_after_sweep: verdict screen and its keys; deep scan and pages from there
show_verdict:
        lda #0
        sta page
        jsr verdict_screen
@l:     jsr render_scene
        lda verdict             ; MATCH: the tank blows up with the explosion sound
        cmp #V_MATCH
        bne @k
        lda boomed
        bne @k
        lda sfx
        cmp #2
        bne @k
        inc boomed
        jsr explode_start
@k:     jsr poll_keys
        lsr a
        bcs @start
        lsr a
        bcs @select
        lsr a
        bcc @l
        jsr replay_tune
        jmp @l
@start: jmp deep_scan
@select:
        lda #1
        sta page
        jmp show_page

; text pages: 1 = raw data, 2 = deep scan results
show_page:
        lda #4
        sta uistate
        jsr open_text
        jsr clear_screen
        lda page
        cmp #2
        beq @r
        jsr draw_raw
        jmp @f
@r:     jsr draw_results
@f:     SETPTR 23, 0
        lda deep_done
        bne @a
        STR "START: DEEP SCAN    SELECT: NEXT PAGE"
        jmp @l
@a:     STR "START: RUN AGAIN    SELECT: NEXT PAGE"
@l:     jsr wait_frame
        jsr poll_keys
        lsr a
        bcs @start
        lsr a
        bcc @l
        lda page                ; SELECT: raw -> results (after a deep scan) -> verdict
        cmp #1
        bne @v
        lda deep_done
        beq @v
        lda #2
        sta page
        jmp show_page
@v:     jmp show_verdict
@start: lda deep_done
        bne @again
        jmp deep_scan
@again: jmp run_all

deep_scan:
        lda #5
        sta uistate
        jsr scan_prepare
        jsr do_bz
        lda #1
        sta deep_done
        lda #2
        sta page
        jmp show_page

; ---------------------------------------------------------------- result code
; 70 bits, written as 14 characters from a 32-letter alphabet without 0, O, 1 or I:
;   version 2 (=1), class 3, parameter 17 (offset, edge, start state or distinct values,
;   two's complement for offsets), PAL 1, XL/XE 1, danger 2, varied clocks 8, best fit 8,
;   sweep code V 16, then a 12-bit check: CRC-16/CCITT-FALSE of the first 58 bits and 6 zero
;   bits, low 12 bits. tools/pokeymodel.py --code decodes it.
make_code:
        jsr code_clear
        jsr code_fields
        lda #0
        ldx #6
        jsr pushbits
        jsr crc_init
        ldx #1
@c:     stx gk
        lda cbuf, x
        jsr crc_byte
        ldx gk
        inx
        cpx #9
        bne @c
        lda crc
        sta ck0
        lda crc + 1
        and #$0F
        sta ck1
        jsr code_clear
        jsr code_fields
        lda ck1
        ldx #4
        jsr pushbits
        lda ck0
        ldx #8
        jsr pushbits
        jsr cshl                ; 70 bits to the top of the 72
        jsr cshl
        ldx #0
@s:     stx gk
        lda #0
        sta gv
        ldy #5
@b:     jsr cshl
        rol gv
        dey
        bne @b
        ldy gv
        lda code_alpha, y
        ldx gk
        sta codebuf, x
        inx
        cpx #14
        bne @s
        rts

code_clear:
        lda #0
        ldx #8
@z:     sta cbuf, x
        dex
        bpl @z
        rts

cshl:   asl cbuf + 8
        rol cbuf + 7
        rol cbuf + 6
        rol cbuf + 5
        rol cbuf + 4
        rol cbuf + 3
        rol cbuf + 2
        rol cbuf + 1
        rol cbuf
        rts

; pushbits: the low X bits of A (X = 1-8), most significant first
pushbits:
        sta gv
        stx gn
        lda #8
        sec
        sbc gn
        tay
        beq @p
@a:     asl gv
        dey
        bne @a
@p:     asl gv
        jsr @in
        dec gn
        bne @p
        rts
@in:    rol cbuf + 8
        rol cbuf + 7
        rol cbuf + 6
        rol cbuf + 5
        rol cbuf + 4
        rol cbuf + 3
        rol cbuf + 2
        rol cbuf + 1
        rol cbuf
        rts

code_fields:
        lda #1
        ldx #2
        jsr pushbits
        lda class
        ldx #3
        jsr pushbits
        jsr code_param          ; gi:gj:gk = 17-bit parameter (high bit, middle, low)
        lda gi
        ldx #1
        jsr pushbits
        lda gj
        ldx #8
        jsr pushbits
        lda gk
        ldx #8
        jsr pushbits
        lda ispal
        ldx #1
        jsr pushbits
        lda isxl
        ldx #1
        jsr pushbits
        lda danger
        ldx #2
        jsr pushbits
        lda varied
        ldx #8
        jsr pushbits
        lda bestm
        ldx #8
        jsr pushbits
        lda crcv + 1
        ldx #8
        jsr pushbits
        lda crcv
        ldx #8
        jmp pushbits

code_param:
        lda #0
        sta gi
        sta gj
        sta gk
        lda class
        cmp #C_LAG
        bne @1
        lda lagn
        sta gk
        rts
@1:     cmp #C_FREE
        bne @2
        rts
@2:     cmp #C_STATE
        bne @3
        lda qpos
        sta gk
        lda qpos + 1
        sta gj
        lda qpos + 2
        and #1
        sta gi
        rts
@3:     cmp #C_EDGE
        bne @4
        lda edgelo
        jmp @sx
@4:     lda bestd               ; exact, offset, no fit
@sx:    sta gk
        bpl @x
        lda #$FF
        sta gj
        lda #1
        sta gi
@x:     rts

        .segment "RODATA"
code_alpha: .byte "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
head_lo:    .byte <HEADBUF, <(HEADBUF + 20), <(HEADBUF + 40)
hue_amber:  .byte $10, $20      ; NTSC, PAL
rd_clk_lo:  .byte 94, 95, 96, <219, <221
rd_clk_hi:  .byte 0, 0, 0, >219, >221
rd_idx:     .byte 94 - SW_FIRST, 95 - SW_FIRST, 96 - SW_FIRST, 219 - SW_FIRST, 221 - SW_FIRST
        .include "font.inc"
        .segment "CODE"
