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
ui_init:                        ; (the character set loads straight to FONT)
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
        PRINT 11, 2, .concat("POKEY RESET TEST ", VERSION)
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
        ; wobble: any clock 90-100 or 215-225 varied between trials, or a rare chip; never for
        ; an emulator. The verdict screen then asks for the deep scan.
        lda #0
        sta wobble
        lda verdict
        cmp #V_EMU
        beq @x
        cmp #V_RARE
        beq @w
.ifdef FORCE_VERDICT
        rts                     ; example builds: only the forced RARE screen asks
.endif
        ldx #90 - SW_FIRST
@a:     lda sn1, x
        cmp #64
        bne @w
        inx
        cpx #100 - SW_FIRST + 1
        bne @a
        ldx #215 - SW_FIRST
@b:     lda sn1, x
        cmp #64
        bne @w
        inx
        cpx #225 - SW_FIRST + 1
        bne @b
        rts
@w:     lda #1
        sta wobble
@x:     rts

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

; verdict_screen: build and open the verdict screen (or, after a deep scan, the combined
; screen); play its sound if vsound is set. Every story is at most 3 rows (0-2); the code
; rows are 3-5; row 6 the timing check (on MAME-LIKE, the line for emulator authors), row 7 the
; 9-bit check; rows 8-9 ask for the photograph and say where to post it; rows 10-11 the keys,
; with the release at the right of row 11.
verdict_screen:
        jsr vscreen_clear
        jsr verdict_head
        lda deep_done
        beq @q
        jmp combined_screen
@q:     lda verdict
        cmp #V_MATCH
        beq *+5
        jmp @n1
        PRINT 0, 0, "THIS PATTERN COULD CORRUPT A BATTLEZONE"
        PRINT 1, 0, "SCORE. ONLY REAL HARDWARE COUNTS."
        PRINT 2, 0, "ALTIRRA CAN ALSO SHOW MATCH."
        jmp @c
@n1:    cmp #V_RARE
        beq *+5
        jmp @n2
        PRINT 0, 0, "WE HAVEN'T SEEN THIS ONE. IT DOESN'T"
        PRINT 1, 0, "MATCH BATTLEZONE'S TRAIT, BUT IT SHOWS"
        PRINT 2, 0, "OTHER POSSIBLE POKEY BEHAVIOUR."
        jmp @c
@n2:    cmp #V_EMU
        beq *+5
        jmp @n3
        PRINT 0, 0, "MAME-LIKE BEHAVIOUR; NOT PROOF OF"
        PRINT 1, 0, "EMULATION. RANDOM HOLDS BETWEEN"
        PRINT 2, 0, "UPDATES. REAL HARDWARE COUNTS."
        jmp @c
@n3:    PRINT 0, 0, "THANK YOU! THIS RESULT STILL MATTERS:"
        PRINT 1, 0, "EVERY CHIP TESTED NARROWS THE SEARCH."
@c:     lda #3
        jsr put_code_rows
        PRINT 11, 32, VERSION       ; release, for photos (row 11 text ends by column 29)
        lda verdict
        cmp #V_EMU
        bne @tc
        PRINT 6, 0, "EMULATOR AUTHORS: COMPARE THIS CODE."
        jmp @nc
@tc:    lda #6
        jsr row_ptr
        jsr put_tcheck
@nc:    lda #7
        jsr row_ptr
        jsr put_nine
        PRINT 8, 0, "PHOTOGRAPH THIS SCREEN FIRST, POST IT AT"
        PRINT 9, 0, "GITHUB.COM/MARKHAWK/POKEY-RESET-TEST"
        lda #$06
        sta rowlum + 6
        sta rowlum + 7
        sta rowlum + 10
        sta rowlum + 11
        lda #$0E
        sta rowlum + 8
        lda wobble
        bne @wb
        PRINT 10, 0, "START: DEEP SCAN (15 MIN)  OPTION: TUNE"
        PRINT 11, 0, "SELECT: RAW DATA"
        jmp vs_open
@wb:    PRINT 10, 0, "CHIP WOBBLES: START RUNS THE DEEP SCAN"
        PRINT 11, 0, "SELECT: RAW DATA  OPTION: TUNE"
        lda #$0E
        sta rowlum + 10
        jmp vs_open

; "TIMING CHECK: OK (19 REFRESH GROUPS)" at ptr. SPLIT names the first clock of the group and the
; offset that fits it best, and says the verdict stands: the check is about the program's own
; timing, not the chip. At most 40 characters: "TIMING SPLIT 226, NO FIT: VERDICT STANDS"
; when no offset from -16 to +16 fits more than half the group's clocks.
.assert NGRP = 19, error, "put_tcheck says 19 refresh groups"
put_tcheck:
        lda tcheck
        cmp #2
        beq @2
        pha
        STR "TIMING CHECK: "
        pla
        bne @1
        STR "NOT POSSIBLE (NO OFFSET)"
        rts
@1:     STR "OK (19 REFRESH GROUPS)"
        rts
@2:     STR "TIMING SPLIT "
        lda #SW_FIRST
        sta num
        lda #0
        sta num + 1
        sta num + 2
        sta num + 3
        tax
@g:     cpx tgrp
        beq @p
        lda num
        clc
        adc grp_len, x
        sta num
        bcc *+4
        inc num + 1
        inx
        bne @g
@p:     jsr putdec_l
        lda toff
        cmp #$80
        bne @o
        STR ", NO FIT"
        jmp @v
@o:     STR " ("
        lda toff
        jsr putsd
        lda #')'
        jsr putc
@v:     STR ": VERDICT STANDS"
        rts

; "9-BIT CHECK: OK (00 DF EE 16 B9 SEEN)" at ptr. Information only: it never changes the verdict
; (the pattern is from the Altirra manual, which does not say it was checked on hardware)
put_nine:
        STR "9-BIT CHECK: "
        lda nine
        cmp #1
        bne @f
        STR "OK (00 DF EE 16 B9 SEEN)"
        rts
@f:     STR "NOT SEEN (00 DF EE 16 B9)"
        rts

; the headline and colours of the verdict (the same on the combined screen)
verdict_head:
        lda verdict
        cmp #V_MATCH
        bne @n1
        lda #6
        sta hmodes + 1
        sta hmodes + 2
        lda #3
        sta hrows
        HEAD 0, "!!! MATCH !!!"
        HEAD 1, "PATTERN FITS THE"
        HEAD 2, "BATTLEZONE TRAIT"
        lda #HUE_GREEN
        sta huec
        lda #1
        sta canim
        sta hud
        rts
@n1:    cmp #V_RARE
        bne @n2
        HEAD 0, "OTHER BEHAVIOUR"
        HEAD 1, "PLEASE POST IT!"
        ldx ispal
        lda hue_amber, x
        sta huec
        rts
@n2:    cmp #V_EMU
        bne @n3
        HEAD 0, "MAME-LIKE"
        HEAD 1, "BEHAVIOUR"
        jmp @g
@n3:    HEAD 0, "YOUR POKEY IS"
        HEAD 1, "INNOCENT"
@g:     lda #HUE_GREEN
        sta huec
        rts

; after a deep scan: the verdict, the deep scan's counts, one code for both
combined_screen:
        lda dfull
        beq @inc
        PRINT 0, 0, "DEEP SCAN: 1,048,576 TRIALS, COMPLETE."
        jmp @t
@inc:   SETPTR 0, 0
        jsr put_incomplete
        lda #$0E
        sta rowlum
@t:     PRINT 1, 0, "TEMP1=$88 (SCORE CORRUPTING):"
        jsr n88_num
        lda #8
        jsr putdec
        lda #0                  ; the two commonest triples (sorted by count)
        sta gi
@e:     lda gi
        cmp nent
        bcc *+5
        jmp @c
        clc
        adc #8
        jsr row_ptr
        STR "TOP "
        ldx gi
        lda e_r1, x
        jsr puthex
        jsr space
        ldx gi
        lda e_r2, x
        jsr puthex
        jsr space
        ldx gi
        lda e_r3, x
        jsr puthex
        ldx gi
        lda e_c, x
        beq @c1
        STR " AT 219:"
        jmp @c2
@c1:    STR " AT 221:"
@c2:    ldx gi
        lda e_n0, x
        sta num
        lda e_n1, x
        sta num + 1
        lda e_n2, x
        sta num + 2
        lda e_n3, x
        sta num + 3
        lda #8
        jsr putdec
        STR " $"
        ldx gi
        lda e_r3, x
        sta r3v
        lda e_r2, x
        jsr temp1_ab
        jsr puthex
        lda gi
        clc
        adc #8
        tax
        lda #$06
        sta rowlum, x
        inc gi
        lda gi
        cmp #2
        beq *+5
        jmp @e
@c:     lda #2
        jsr put_code_rows
        PRINT 5, 0, "PHOTOGRAPH THIS SCREEN TOO, POST IT AT"
        PRINT 6, 0, "GITHUB.COM/MARKHAWK/POKEY-RESET-TEST"
        PRINT 7, 32, VERSION        ; release, for photos (the checks end by column 29)
        SETPTR 7, 0                 ; "TIMING: OK  9-BIT: OK" (or NOT SEEN); "-" when the timing check is not possible
        STR "TIMING: "
        ldx tcheck
        bne @t1
        lda #'-'
        jsr putc
        jmp @t3
@t1:    dex
        bne @t2
        STR "OK"
        jmp @t3
@t2:    STR "SPLIT"
@t3:    STR "  9-BIT: "
        lda nine
        cmp #1
        bne @t4
        STR "OK"
        jmp @t5
@t4:    STR "NOT SEEN"
@t5:    lda #$06
        sta rowlum + 7
        PRINT 10, 0, "START: DEEP SCAN AGAIN  OPTION: TUNE"
        PRINT 11, 0, "SELECT: RAW DATA AND DEEP SCAN PAGES"
        lda #$0E
        sta rowlum + 5
        lda #$06
        sta rowlum + 10
        sta rowlum + 11
        ; fall through

vs_open:
        jsr open_vscreen
        lda #3
        sta uistate
        lda vsound
        beq @x
        lda #0
        sta vsound
        jmp verdict_sound
@x:     rts

; "INCOMPLETE: 123456 OF 1,048,576 TRIALS" at ptr
put_incomplete:
        STR "INCOMPLETE: "
        ldx #3
@c:     lda tr, x
        sta num, x
        dex
        bpl @c
        jsr putdec_l
        STR " OF 1,048,576 TRIALS"
        rts

n88_num:                        ; num = n88
        ldx #3
@c:     lda n88, x
        sta num, x
        dex
        bpl @c
        rts

; count88: n88 = trials whose triple gives TEMP1 = $88 (kept triples, 221 trials only: is88)
count88:
        ldx #3
        lda #0
@z:     sta n88, x
        dex
        bpl @z
        sta gi
@e:     lda gi
        cmp nent
        bcs @x
        ldx gi
        jsr is88
        bne @n
        ldx gi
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
@n:     inc gi
        jmp @e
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
@c:     lda codelen             ; dashes: 5-5-4 (quick) or 4-4-4-4 (combined)
        cmp #16
        beq @16
        cpx #5
        beq @dash
        cpx #10
        beq @dash
        bne @ch
@16:    txa
        beq @ch
        and #3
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
        cpx codelen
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
; Verdict (or combined) screen: START deep scan, SELECT pages, OPTION the tune; nothing else.
; Pages: SELECT only (raw data; after a deep scan also its totals and minute by minute).
; RESET reruns everything from the title (DOSINI, set at the start).
show_verdict:
        lda #0
        sta page
        jsr verdict_screen
        jsr key_sync            ; keys already held (from the scan or a page) don't count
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

; text pages: 1 = raw data, 2 = deep scan totals, 3 = minute by minute
show_page:
        lda #4
        sta uistate
        jsr open_text
        jsr clear_screen
        lda page
        cmp #2
        beq @r
        cmp #3
        beq @mn
        jsr draw_raw
        jmp @f
@mn:    jsr draw_minutes
        jmp @f
@r:     jsr draw_results
@f:     PRINT 23, 0, "SELECT: NEXT PAGE"
        jsr key_sync
@l:     jsr wait_frame
        jsr poll_keys
        and #2
        beq @l
        lda deep_done           ; SELECT: raw -> totals -> by minute (after a deep scan) -> verdict
        beq @v
        lda page
        cmp #3
        beq @v
        inc page
        jmp show_page
@v:     jmp show_verdict

deep_scan:
        lda #5
        sta uistate
        lda #0
        sta dfull
        jsr scan_prepare
        jsr wait_release        ; START from the verdict screen: let go first
        jsr do_bz
        jsr sort_entries
        jsr count88
        jsr make_code2
        lda #1
        sta deep_done
        sta vsound              ; the verdict's sound again: the scan has finished
        jmp show_verdict

; ---------------------------------------------------------------- deep scan, minute by minute
; Minutes are counted in video frames (3595 NTSC, 2992 PAL) from the start of the deep scan,
; so warm-up drift shows. minute_tick runs after every trial, outside the timed code.
minutes_clear:
        lda #0
        sta minute
        sta mbase
        sta fcnt
        sta fcnt + 1
        sta lastvc
        tax
@z:     sta e_m0, x
        sta e_m1, x
        sta e_m2, x
        inx
        bne @z
        ldx #15
@t:     sta mtr0, x
        sta mtr1, x
        sta mtr2, x
        dex
        bpl @t
        rts

minute_tick:
        ldx minute
        inc mtr0, x
        bne @v
        inc mtr1, x
        bne @v
        inc mtr2, x
@v:     lda VCOUNT              ; a new frame when VCOUNT has gone down since the last trial
        cmp lastvc
        sta lastvc
        bcs @x
        inc fcnt
        bne @c
        inc fcnt + 1
@c:     ldy ispal
        lda fcnt
        cmp fpm_lo, y
        bne @x
        lda fcnt + 1
        cmp fpm_hi, y
        bne @x
        lda #0
        sta fcnt
        sta fcnt + 1
        lda minute
        cmp #14                 ; the 15th row takes the rest
        bcs @x
        inc minute
        lda minute
        asl a
        asl a
        asl a
        asl a
        sta mbase
@x:     rts

; pm_inc: X = triple slot: count it in this minute
pm_inc: txa
        clc
        adc mbase
        tay
        lda e_m0, y
        clc
        adc #1
        sta e_m0, y
        bcc @r
        lda e_m1, y
        adc #0
        sta e_m1, y
        bcc @r
        lda e_m2, y
        adc #0
        sta e_m2, y
@r:     rts

; the page: top three triples (A, B, C) and TEMP1=$88 trials in each minute
draw_minutes:
        lda #0
        sta inv
        jsr sort_entries
        PRINT 0, 0, "DEEP SCAN, MINUTE BY MINUTE"
        PRINT 1, 0, "COUNTS OF THE TOP 3 TRIPLES (R1 R2 R3"
        PRINT 2, 0, "CLK) AND OF TEMP1=$88 TRIALS:"
        lda #0
        sta gi                  ; A, B, C on rows 3-5
@lab:   lda gi
        cmp nent
        bcs @hd
        clc
        adc #3
        jsr row_ptr
        ldx gi
        lda abc_t, x
        jsr putc
        lda #'='
        jsr putc
        ldx gi
        lda e_r1, x
        jsr puthex
        jsr space
        ldx gi
        lda e_r2, x
        jsr puthex
        jsr space
        ldx gi
        lda e_r3, x
        jsr puthex
        jsr space
        ldx gi
        lda e_c, x
        beq @c1
        STR "219"
        jmp @c2
@c1:    STR "221"
@c2:    inc gi
        lda gi
        cmp #3
        bne @lab
@hd:    PRINT 6, 0, "MN  TRIALS      A      B      C    $88"
        lda #0
        sta gj                  ; minute
@row:   lda gj
        clc
        adc #7
        jsr row_ptr
        lda gj
        clc
        adc #1
        ldx #2
        jsr putdec_a
        ldx gj
        lda mtr0, x
        sta num
        lda mtr1, x
        sta num + 1
        lda mtr2, x
        sta num + 2
        lda #0
        sta num + 3
        lda #8
        jsr putdec
        lda #0
        sta gi
@col:   lda gi                  ; A, B, C
        cmp nent
        bcs @blank
        jsr pm_num
        lda #7
        jsr putdec
        jmp @cn
@blank: STR "       "
@cn:    inc gi
        lda gi
        cmp #3
        bne @col
        lda #0                  ; TEMP1=$88: every kept triple that gives it (221 trials: is88)
        sta n88
        sta n88 + 1
        sta n88 + 2
        sta gi
@e:     lda gi
        cmp nent
        bcs @ep
        ldx gi
        jsr is88
        bne @en
        jsr pm_num
        lda n88
        clc
        adc num
        sta n88
        lda n88 + 1
        adc num + 1
        sta n88 + 1
        lda n88 + 2
        adc num + 2
        sta n88 + 2
@en:    inc gi
        jmp @e
@ep:    lda n88
        sta num
        lda n88 + 1
        sta num + 1
        lda n88 + 2
        sta num + 2
        lda #0
        sta num + 3
        lda #7
        jsr putdec
        lda gj
        cmp minute
        beq @end
        inc gj
        jmp @row
@end:   PRINT 22, 0, "MINUTES OF REAL TIME; THE LAST IS PART."
        rts

; pm_num: num = count of sorted triple gi in minute gj
pm_num: ldx gi
        lda gj
        asl a
        asl a
        asl a
        asl a
        clc
        adc e_id, x
        tay
        lda e_m0, y
        sta num
        lda e_m1, y
        sta num + 1
        lda e_m2, y
        sta num + 2
        lda #0
        sta num + 3
        rts

; ---------------------------------------------------------------- result code
; Written as characters from a 32-letter alphabet without 0, O, 1 or I. The parameter is the
; offset, edge, start state or count of distinct values (two's complement for offsets).
; v1.2 writes version 3 in both codes; v1.0 to v1.1.1 wrote 1 (quick) and 2 (combined), with a
; 16-bit sweep digest where version 3 has the digest's low 12 bits and the two checks. The
; lengths and bit counts are unchanged, so tools/pokeymodel.py --code tells them apart by version.
; Quick code (after the sweep), 14 characters, 70 bits: version 3 (2 bits), class 3, parameter
; 17, PAL 1, XL 1, danger 2, varied 8, best match 8, sweep digest 12 (low 12 bits of V), timing
; check 2, 9-bit check 2, then a 12-bit check. Combined code (after a deep scan), 16 characters,
; 80 bits: version 3, class 3, parameter 17, PAL 1, XL 1, danger 2, sweep digest 12, timing
; check 2, 9-bit check 2, complete 1, trials/1024 10 (1023 when complete), TEMP1=$88 count 15
; (0 + 14 bits exact, or 1 + count/128), then the 12-bit check.
; The check is CRC-16/CCITT-FALSE of the data bits padded with zeros to whole bytes, low 12 bits.
; tools/pokeymodel.py --code decodes all three versions.
make_code:
        lda #14
        sta codelen
        lda #2                  ; CRC over cbuf+2..9 (58 bits + 6 zeros)
        sta gi
        jsr code_clear
        jsr code_fields
        lda #0
        ldx #6
        jsr pushbits
        jsr code_check
        jsr code_clear
        jsr code_fields
        jsr push_check
        ldx #10                 ; 70 bits to the top of the 80
@t:     jsr cshl
        dex
        bne @t
        jmp code_chars

make_code2:
        lda #16
        sta codelen
        lda #1                  ; CRC over cbuf+1..9 (68 bits + 4 zeros)
        sta gi
        jsr code_clear
        jsr code_fields2
        lda #0
        ldx #4
        jsr pushbits
        jsr code_check
        jsr code_clear
        jsr code_fields2
        jsr push_check
        jmp code_chars

code_check:                     ; ck1:ck0 = check over cbuf+gi..cbuf+9
        jsr crc_init
        ldx gi
@c:     stx gk
        lda cbuf, x
        jsr crc_byte
        ldx gk
        inx
        cpx #10
        bne @c
        lda crc
        sta ck0
        lda crc + 1
        and #$0F
        sta ck1
        rts

push_check:
        lda ck1
        ldx #4
        jsr pushbits
        lda ck0
        ldx #8
        jmp pushbits

code_chars:                     ; codelen characters from the top of cbuf
        ldx #0
@s:     stx gj
        lda #0
        sta gv
        ldy #5
@b:     jsr cshl
        rol gv
        dey
        bne @b
        ldy gv
        lda code_alpha, y
        ldx gj
        sta codebuf, x
        inx
        cpx codelen
        bne @s
        rts

code_clear:
        lda #0
        ldx #9
@z:     sta cbuf, x
        dex
        bpl @z
        rts

cshl:   asl cbuf + 9
        rol cbuf + 8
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
@in:    rol cbuf + 9
        rol cbuf + 8
        rol cbuf + 7
        rol cbuf + 6
        rol cbuf + 5
        rol cbuf + 4
        rol cbuf + 3
        rol cbuf + 2
        rol cbuf + 1
        rol cbuf
        rts

code_head:                      ; version (A), class, parameter, PAL, XL, danger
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
        jmp pushbits

push_crcv:                      ; sweep digest (low 12 bits), timing check, 9-bit check
        lda crcv + 1
        ldx #4
        jsr pushbits
        lda crcv
        ldx #8
        jsr pushbits
        lda tcheck
        ldx #2
        jsr pushbits
        lda nine
        ldx #2
        jmp pushbits

code_fields:
        lda gi
        pha
        lda #3
        jsr code_head
        pla
        sta gi
        lda varied
        ldx #8
        jsr pushbits
        lda bestm
        ldx #8
        jsr pushbits
        jmp push_crcv

code_fields2:
        lda gi
        pha
        lda #3
        jsr code_head
        pla
        sta gi
        jsr push_crcv
        lda dfull
        ldx #1
        jsr pushbits
        lda dfull               ; trials / 1024: 10 bits, 1023 when complete
        beq @part
        lda #3
        ldx #2
        jsr pushbits
        lda #$FF
        ldx #8
        jsr pushbits
        jmp @n88
@part:  lda tr + 2
        lsr a
        lsr a
        ldx #2
        jsr pushbits
        lda tr + 2
        and #3
        sta gv
        lda tr + 1
        lsr a
        lsr a
        sta gn
        lda gv
        asl a
        asl a
        asl a
        asl a
        asl a
        asl a
        ora gn
        ldx #8
        jsr pushbits
@n88:   lda n88 + 2             ; TEMP1=$88 trials: exact below 16384
        ora n88 + 3
        bne @big
        lda n88 + 1
        cmp #$40
        bcs @big
        lda #0
        ldx #1
        jsr pushbits
        lda n88 + 1
        ldx #6
        jsr pushbits
        lda n88
        ldx #8
        jmp pushbits
@big:   lda #1                  ; else count / 128
        ldx #1
        jsr pushbits
        lda n88 + 1
        asl a
        lda n88 + 2
        rol a
        ldx #6
        jsr pushbits
        lda n88
        asl a
        lda n88 + 1
        rol a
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
abc_t:      .byte "ABC"
fpm_lo:     .byte <3595, <2992  ; video frames a minute: NTSC, PAL
fpm_hi:     .byte >3595, >2992
head_lo:    .byte <HEADBUF, <(HEADBUF + 20), <(HEADBUF + 40)
hue_amber:  .byte $10, $20      ; NTSC, PAL
rd_clk_lo:  .byte 94, 95, 96, <219, <221
rd_clk_hi:  .byte 0, 0, 0, >219, >221
rd_idx:     .byte 94 - SW_FIRST, 95 - SW_FIRST, 96 - SW_FIRST, 219 - SW_FIRST, 221 - SW_FIRST
        .segment "FONTDATA"     ; loaded straight to FONT ($7000), not copied
        .include "font.inc"
        .assert font_data = FONT, error, "the character set must load at FONT"
        .segment "CODE"
