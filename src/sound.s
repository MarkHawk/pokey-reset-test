; sound.s: the music player and sound effects. Runs from the vertical blank interrupt, and only
; after the measurement: scan_prepare (ui.s) switches interrupts off and puts POKEY back to the
; scan's settings (AUDCTL = 0, every channel silent) before any trial.
;
; Voices (tools/mktune.py has the data format): LEAD on channels 1+2 joined (16-bit, 1.79 MHz),
; HARM on channel 3 and BASS on channel 4 (64 kHz). Time runs in 1/50 s ticks on PAL and NTSC
; (the VBI skips every sixth NTSC frame), so the tune plays at the same speed on both.

        .segment "CODE"

; sound_init: POKEY for music. Called with interrupts already set up; safe to call any time
; after the measurement.
sound_init:
        lda #0
        sta m_on
        sta sfx
        jsr snd_quiet
        lda #3                  ; keyboard scan on, out of initialisation mode: polys and timers run
        sta SKCTL
        lda #$50                ; channel 1 at 1.79 MHz, channels 1+2 joined; 3 and 4 at 64 kHz
        sta AUDCTL
        ldx ispal
        lda f16lo_t, x
        sta f16lp
        lda f16lo_h, x
        sta f16lp + 1
        lda f16hi_t, x
        sta f16hp
        lda f16hi_h, x
        sta f16hp + 1
        lda f8_t, x
        sta f8p
        lda f8_h, x
        sta f8p + 1
        rts

snd_quiet:
        lda #0
        sta AUDC1
        sta AUDC2
        sta AUDC3
        sta AUDC4
        rts

; play_song: A = song number (SONG_LONG, SONG_STING, SONG_OOPS)
play_song:
        sta ps_t                ; (own temporary: the VBI uses mt)
        lda #0
        sta m_on                ; the VBI leaves the voices alone while we set them up
        sta sfx
        lda ps_t
        asl a
        clc
        adc ps_t                ; 3 streams a song
        tay
        ldx #0
@v:     lda song_tab_lo, y
        sta m_ptr, x
        lda song_tab_hi, y
        sta m_ptr + 1, x
        lda #1
        sta m_tim, x
        lda #0
        sta m_note, x
        sta m_pos, x
        iny
        inx
        inx
        cpx #6
        bne @v
        lda #0
        sta m_arp
        sta sfx
        lda #7                  ; bit per voice
        sta m_on
        rts

; start_alarm: siren, explosion, a short pause, then the long tune (MATCH screen)
start_alarm:
        lda #0
        sta m_on
        jsr snd_quiet
        lda #<1400
        sta sirn
        lda #>1400
        sta sirn + 1
        lda #0
        sta sfxt
        lda #1
        sta sfx
        rts

; ---------------------------------------------------------------- one tick (from the VBI)
music_tick:
        lda sfx
        beq @mus
        jmp sfx_tick
@mus:   lda m_on
        bne @go
        rts
@go:    inc m_arp
        lda m_arp
        cmp #3
        bcc @a
        lda #0
        sta m_arp
@a:     ldx #0
        jsr voice
        ldx #2
        jsr voice
        ldx #4
        jsr voice
        rts

; voice X (0, 2, 4): advance the stream, then set the channel
voice:  lda m_on
        and vbit, x
        bne @live
        rts
@live:  dec m_tim, x
        bne @hold
        lda (m_ptr, x)          ; next event: ticks, note
        bne @ev
        lda m_on                ; end of this voice
        eor vbit, x
        sta m_on
        jmp v_silence
@ev:    sta m_tim, x
        sta m_dur, x
        inc m_ptr, x
        bne @p1
        inc m_ptr + 1, x
@p1:    lda (m_ptr, x)
        sta m_note, x
        inc m_ptr, x
        bne @p2
        inc m_ptr + 1, x
@p2:    lda #0
        sta m_pos, x
        beq @out
@hold:  inc m_pos, x
        bne @out
        dec m_pos, x            ; saturate at 255
@out:   cpx #2
        bcs @nl
        jmp v_lead
@nl:    bne @nb
        jmp v_harm
@nb:    jmp v_bass

v_silence:
        cpx #2
        bcc @l
        beq @h
        lda #0
        sta AUDC4
        rts
@h:     lda #0
        sta AUDC3
        rts
@l:     lda #0
        sta AUDC2
        sta AUDC1
        rts

; LEAD: 16-bit pure tone, envelope, release, vibrato on long notes
v_lead: lda m_note
        bne @n
        jmp v_silence
@n:     sec
        sbc #TUNE_LEAD_LO
        tay
        lda (f16lp), y
        sta mt
        lda (f16hp), y
        sta mt2
        lda m_dur
        cmp #20
        bcc @nv
        lda m_pos
        cmp #10
        bcc @nv
        and #7
        tax
        lda vibtri, x
        beq @nv0
        bmi @neg
        tax                     ; 1 or 2 steps up
@up:    lda mt
        clc
        adc vib16, y
        sta mt
        bcc @u2
        inc mt2
@u2:    dex
        bne @up
        beq @nv0
@neg:   eor #$FF                ; 1 or 2 steps down
        clc
        adc #1
        tax
@dn:    lda mt
        sec
        sbc vib16, y
        sta mt
        bcs @d2
        dec mt2
@d2:    dex
        bne @dn
@nv0:   ldx #0
@nv:    lda mt
        sta AUDF1
        lda mt2
        sta AUDF2
        lda m_tim               ; release: the last two ticks of a note are quiet
        cmp #3
        bcs @e
        lda #4
        bne @v
@e:     ldy m_pos
        cpy #16
        bcc @t
        ldy #15
@t:     lda env_lead, y
@v:     ora #$A0
        sta AUDC2
        lda #$A0
        sta AUDC1
        ldx #0
        rts

; HARM: an arpeggio over the chord (a new note every tick), or a bell
v_harm: ldy m_note + 2
        bne @n
        lda #0
        sta AUDC3
        rts
@n:     bmi @bell
        lda m_arp
        beq @r0
        cmp #1
        beq @r1
        lda chord_c, y
        jmp @p
@r1:    lda chord_b, y
        jmp @p
@r0:    lda chord_a, y
@p:     sec
        sbc #TUNE_B8_LO
        tay
        lda (f8p), y
        sta AUDF3
        ldy m_pos + 2
        cpy #16
        bcc @t
        ldy #15
@t:     lda env_harm, y
        ora #$A0
        sta AUDC3
        ldx #2
        rts
@bell:  tya                     ; bell: the note, struck, with an echo
        and #$7F
        sec
        sbc #TUNE_B8_LO
        tay
        lda (f8p), y
        sta AUDF3
        ldy m_pos + 2
        cpy #16
        bcc @bt
        ldy #15
@bt:    lda env_bell, y
        ora #$A0
        sta AUDC3
        ldx #2
        rts

; BASS: bouncing octave eighths, a cannon (noise with a fast decay) or a deep explosion (slow decay)
v_bass: lda m_note + 4
        bne @n
        lda #0
        sta AUDC4
        rts
@n:     cmp #TUNE_CANNON
        beq @boom
        cmp #TUNE_DEEP
        beq @deep
        sec
        sbc #TUNE_B8_LO
        tay
        lda (f8p), y
        sta AUDF4
        ldy m_pos + 4
        cpy #16
        bcc @t
        ldy #15
@t:     lda env_bass, y
        ora #$A0
        sta AUDC4
        ldx #4
        rts
@boom:  lda m_pos + 4           ; the rumble deepens as it fades
        asl a
        asl a
        asl a
        adc #$30
        bcc @f
        lda #$FF
@f:     sta AUDF4
        ldy m_pos + 4
        cpy #16
        bcc @bt
        ldy #15
@bt:    lda env_cannon, y
        ora #$80                ; 17-bit poly noise
        sta AUDC4
        ldx #4
        rts
@deep:  lda m_pos + 4           ; deep explosion: starts low, sinks further, fades over 64 ticks
        asl a
        bcs @dff
        adc #$70
        bcc @df
@dff:   lda #$FF
@df:    sta AUDF4
        lda m_pos + 4
        lsr a
        lsr a
        cmp #16
        bcc @dt
        lda #15
@dt:    tay
        lda env_cannon, y
        ora #$80
        sta AUDC4
        ldx #4
        rts

; ---------------------------------------------------------------- effects (MATCH screen)
sfx_tick:
        inc sfxt
        lda sfx
        cmp #1
        beq @siren
        cmp #2
        beq @boom
        lda sfxt                ; 3: pause, then the tune
        cmp #15
        bcc @x
        lda #SONG_LONG
        jmp play_song
@x:     rts
@siren: lda sfxt                ; up for 25 ticks, down for 25, twice
        cmp #100
        bcs @to2
        cmp #25
        bcc @rise
        cmp #50
        bcc @fall
        cmp #75
        bcc @rise
@fall:  lda sirn
        clc
        adc #28
        sta sirn
        bcc @out
        inc sirn + 1
        bne @out
@rise:  lda sirn
        sec
        sbc #28
        sta sirn
        bcs @out
        dec sirn + 1
@out:   lda sirn
        sta AUDF1
        lda sirn + 1
        sta AUDF2
        lda #$A0
        sta AUDC1
        lda #$AB
        sta AUDC2
        rts
@to2:   lda #0
        sta AUDC1
        sta AUDC2
        sta sfxt
        lda #2
        sta sfx
        rts
@boom:  lda sfxt                ; 90 ticks of noise on channels 3 and 4, fading
        cmp #90
        bcs @to3
        lsr a
        lsr a
        lsr a                   ; /8: 0-11
        sta mt
        lda #15
        sec
        sbc mt
        ora #$80
        sta AUDC4
        sec
        sbc #3
        cmp #$80
        bcs @c3
        lda #$80
@c3:    sta AUDC3
        lda sfxt
        clc
        adc #$20
        sta AUDF3
        lda sfxt
        asl a
        adc #$40
        bcc @f4
        lda #$FF
@f4:    sta AUDF4
        rts
@to3:   jsr snd_quiet
        lda #0
        sta sfxt
        lda #3
        sta sfx
        rts

        .segment "RODATA"
vbit:       .byte 1, 0, 2, 0, 4
vibtri:     .byte 0, 1, 2, 1, 0, $FF, $FE, $FF
env_lead:   .byte 13, 15, 14, 13, 12, 11, 11, 10, 10, 10, 9, 9, 9, 9, 9, 9
env_harm:   .byte 9, 8, 7, 7, 6, 6, 5, 5, 5, 4, 4, 4, 4, 4, 4, 4
env_bell:   .byte 12, 10, 7, 5, 4, 3, 2, 6, 5, 3, 2, 1, 1, 0, 0, 0
env_bass:   .byte 13, 11, 9, 8, 7, 6, 6, 6, 5, 5, 5, 5, 5, 5, 5, 5
env_cannon: .byte 15, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1
f16lo_t:    .byte <f16lo_ntsc, <f16lo_pal
f16lo_h:    .byte >f16lo_ntsc, >f16lo_pal
f16hi_t:    .byte <f16hi_ntsc, <f16hi_pal
f16hi_h:    .byte >f16hi_ntsc, >f16hi_pal
f8_t:       .byte <f8_ntsc, <f8_pal
f8_h:       .byte >f8_ntsc, >f8_pal
        .include "tune.inc"
        .segment "CODE"
