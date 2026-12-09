; gfx.s: the vector-style graphics band (64 hi-res scan lines, double buffered) for the title and
; verdict screens: horizon, radar, a rotating wireframe tank, its explosion and text in the band.
; Coordinates are 0-255 across (drawn from pixel 32 of 320, so byte column + 4) and 0-63 down.
; Never used during the measurement.

        .segment "CODE"

; ---------------------------------------------------------------- frame
; render_scene: wait for the last frame to be shown, draw the next into the hidden buffer
render_scene:
@w:     lda flipreq
        bne @w
        lda front
        eor #1
        tax
        lda band_hi_t, x
        sta bufhi
        jsr clear_back
        jsr draw_horizon
        jsr draw_radar
        lda xstate
        bne @x
        jsr draw_tank
        jmp @h
@x:     jsr explode_step
        jsr draw_frags
@h:     lda hud
        beq @e
        ldx #1
        ldy #2
        jsr blit_inline
        .byte "SCORE 9600000", 0
@e:
.ifdef FORCE_VERDICT
        ldx #26
        ldy #55
        jsr blit_inline
        .byte "EXAMPLE BUILD", 0
.endif
        lda #1
        sta flipreq
        rts

; clear the hidden buffer (10 pages)
clear_back:
        ldx bufhi
        stx @a0 + 2
        inx
        stx @a1 + 2
        inx
        stx @a2 + 2
        inx
        stx @a3 + 2
        inx
        stx @a4 + 2
        inx
        stx @a5 + 2
        inx
        stx @a6 + 2
        inx
        stx @a7 + 2
        inx
        stx @a8 + 2
        inx
        stx @a9 + 2
        lda #0
        tax
@a0:    sta $6000, x
@a1:    sta $6100, x
@a2:    sta $6200, x
@a3:    sta $6300, x
@a4:    sta $6400, x
@a5:    sta $6500, x
@a6:    sta $6600, x
@a7:    sta $6700, x
@a8:    sta $6800, x
@a9:    sta $6900, x
        inx
        bne @a0
        rts

; ---------------------------------------------------------------- scene parts
draw_horizon:
        lda #0
        sta gi
@l:     ldx gi
        lda hz_x, x
        sta lx0
        lda hz_y, x
        sta ly0
        lda hz_x + 1, x
        sta lx1
        lda hz_y + 1, x
        sta ly1
        jsr drawline
        inc gi
        lda gi
        cmp #HZ_N - 1
        bne @l
        rts

draw_radar:
        lda #0
        sta gi
@l:     ldx gi                  ; the scope: 32 segments
        lda rad_cx, x
        sta lx0
        lda rad_cy, x
        sta ly0
        inx
        txa
        and #31
        tax
        lda rad_cx, x
        sta lx1
        lda rad_cy, x
        sta ly1
        jsr drawline
        inc gi
        lda gi
        cmp #32
        bne @l
        lda t50                 ; the sweep: one turn in 64 ticks
        and #63
        tax
        lda rad_sx, x
        sta lx1
        lda rad_sy, x
        sta ly1
        lda #RADAR_CX
        sta lx0
        lda #RADAR_CY
        sta ly0
        jsr drawline
        lda #RADAR_CX - 4       ; centre mark
        sta lx0
        lda #RADAR_CX + 4
        sta lx1
        lda #RADAR_CY
        sta ly0
        sta ly1
        jsr drawline
        rts

; eptr / eptr2 = this angle's vertex x / y tables; angles 33-63 are angles 31-1 mirrored
tank_ptrs:
        lda t50                 ; one turn in 256 ticks (5 s)
        lsr a
        lsr a
        and #63
        ldx #0
        cmp #33
        bcc @a
        eor #63                 ; 64 - a = (63 - a) + 1
        adc #0                  ; carry is set
        ldx #1
@a:     stx mirror
        tax
        lda #<mod_px
        clc
        adc mod_off_lo, x
        sta eptr
        lda #>mod_px
        adc mod_off_hi, x
        sta eptr + 1
        lda #<mod_py
        clc
        adc mod_off_lo, x
        sta eptr2
        lda #>mod_py
        adc mod_off_hi, x
        sta eptr2 + 1
        rts

; vertex Y of this angle: A = x, gv = y
vertex: lda mirror
        beq @d
        lda mod_mir, y
        tay
        lda (eptr2), y
        sta gv
        lda #2 * TANK_CX
        sec
        sbc (eptr), y
        rts
@d:     lda (eptr2), y
        sta gv
        lda (eptr), y
        rts

draw_tank:
        jsr tank_ptrs
        lda #0
        sta gi
@l:     ldx gi
        ldy mod_ea, x
        jsr vertex
        sta lx0
        lda gv
        sta ly0
        ldx gi
        ldy mod_eb, x
        jsr vertex
        sta lx1
        lda gv
        sta ly1
        jsr drawline
        inc gi
        lda gi
        cmp #MOD_NE
        bne @l
        rts

; ---------------------------------------------------------------- explosion
; the tank's edges become fragments that fly apart and fall; rays flash from the centre
explode_start:
        jsr tank_ptrs
        ldx #0
@e:     stx gi
        ldy mod_ea, x
        jsr vertex
        ldx gi
        sta fx0, x
        lda gv
        sta fy0, x
        ldy mod_eb, x
        jsr vertex
        ldx gi
        sta fx1, x
        lda gv
        sta fy1, x
        lda fx0, x              ; vx from the fragment's side of the tank, plus or minus one
        clc
        adc fx1, x
        ror a
        sec
        sbc #TANK_CX
        cmp #$80
        ror a
        cmp #$80
        ror a
        cmp #$80
        ror a
        cmp #$80
        ror a
        sta gv
        lda RANDOM
        and #2
        sec
        sbc #1
        clc
        adc gv
        sta fvx, x
        lda RANDOM              ; vy: up 1-4
        and #3
        eor #$FF
        sta fvy, x
        lda #1
        sta falive, x
        inx
        cpx #MOD_NE
        bne @e
        lda #1
        sta xstate
        rts

explode_step:
        inc xstate
        lda xstate
        cmp #150                ; a new tank after the debris has gone
        bcc @go
        lda #0
        sta xstate
        rts
@go:    ldx #0
@f:     lda falive, x
        beq @n
        lda fx0, x
        clc
        adc fvx, x
        sta fx0, x
        jsr @cx
        lda fx1, x
        clc
        adc fvx, x
        sta fx1, x
        jsr @cx
        lda fy0, x
        clc
        adc fvy, x
        sta fy0, x
        cmp #64
        bcs @kill
        lda fy1, x
        clc
        adc fvy, x
        sta fy1, x
        cmp #64
        bcs @kill
        lda xstate              ; gravity
        and #3
        bne @n
        inc fvy, x
        jmp @n
@kill:  lda #0
        sta falive, x
@n:     inx
        cpx #MOD_NE
        bne @f
        rts
@cx:    cmp #4                  ; x must stay in 4-250 (a wrap past 0 lands above 250)
        bcc @k2
        cmp #251
        bcs @k2
        rts
@k2:    pla                     ; drop the return address and kill this fragment
        pla
        jmp @kill

draw_frags:
        lda #0
        sta gi
@l:     ldx gi
        lda falive, x
        beq @n
        lda fx0, x
        sta lx0
        lda fy0, x
        sta ly0
        lda fx1, x
        sta lx1
        lda fy1, x
        sta ly1
        jsr drawline
@n:     inc gi
        lda gi
        cmp #MOD_NE
        bne @l
        lda xstate              ; rays for the first 12 frames
        cmp #13
        bcs @x
        lda #0
        sta gi
@r:     ldx gi
        lda #TANK_CX            ; from centre + d * xstate to centre + d * (xstate + 2)
        ldy xstate
@m1:    clc
        adc ray_dx, x
        dey
        bne @m1
        sta lx0
        clc
        adc ray_dx, x
        clc
        adc ray_dx, x
        sta lx1
        lda #TANK_CY
        ldy xstate
@m2:    clc
        adc ray_dy, x
        dey
        bne @m2
        sta ly0
        cmp #64
        bcs @rn
        clc
        adc ray_dy, x
        clc
        adc ray_dy, x
        sta ly1
        cmp #64
        bcs @rn
        jsr drawline
@rn:    inc gi
        lda gi
        cmp #8
        bne @r
@x:     rts

; ---------------------------------------------------------------- text in the band
; blit_inline: X = byte column (0-39), Y = top line; the string follows the JSR
blit_inline:
        stx gj
        sty bl_y
        pla
        sta sptr
        pla
        sta sptr + 1
        lda #1
        sta bl_i
@c:     ldy bl_i
        lda (sptr), y
        beq @end
        sec
        sbc #$20
        sta ptr3
        lda #0
        sta ptr3 + 1
        asl ptr3
        rol ptr3 + 1
        asl ptr3
        rol ptr3 + 1
        asl ptr3
        rol ptr3 + 1
        lda ptr3 + 1
        clc
        adc #>FONT
        sta ptr3 + 1
        ldx bl_y
        lda #0
        sta bl_r
@r:     ldy bl_r
        lda (ptr3), y
        sta bl_v
        lda band_rlo, x
        clc
        adc gj
        sta bptr
        lda band_rhi, x
        adc bufhi
        sta bptr + 1
        ldy #0
        lda bl_v
        sta (bptr), y
        inx
        inc bl_r
        lda bl_r
        cmp #8
        bne @r
        inc gj
        inc bl_i
        jmp @c
@end:   lda bl_i
        clc
        adc sptr
        sta sptr
        lda #0
        adc sptr + 1
        pha
        lda sptr
        pha
        rts

; ---------------------------------------------------------------- lines
; drawline: lx0,ly0 to lx1,ly1 (x 0-255, y 0-63) into the buffer at bufhi
drawline:
        lda lx0
        cmp lx1
        bcc @ok
        beq @ok
        ldx lx1                 ; always draw left to right
        sta lx1
        stx lx0
        lda ly0
        ldx ly1
        sta ly1
        stx ly0
@ok:    lda lx1
        sec
        sbc lx0
        sta ldxa
        ldx ly0
        lda band_rlo, x
        sta bptr
        lda band_rhi, x
        clc
        adc bufhi
        sta bptr + 1
        lda lx0
        and #7
        tax
        lda pixmask, x
        sta pmask
        lda lx0
        lsr a
        lsr a
        lsr a
        clc
        adc #4
        tay
        lda ly1
        sec
        sbc ly0
        bcs @down
        eor #$FF                ; carry is clear: negate
        adc #1
        sta ldya
        lda #<(-40)
        sta ystl
        lda #>(-40)
        sta ysth
        jmp @dir
@down:  sta ldya
        lda #40
        sta ystl
        lda #0
        sta ysth
@dir:   lda ldxa
        cmp ldya
        bcc @ymaj
        lsr a                   ; x-major
        sta lerr
        ldx ldxa
@xl:    lda (bptr), y
        ora pmask
        sta (bptr), y
        txa
        beq @done
        dex
        lsr pmask
        bcc @x1
        ror pmask
        iny
@x1:    lda lerr
        sec
        sbc ldya
        sta lerr
        bcs @xl
        adc ldxa
        sta lerr
        lda bptr
        clc
        adc ystl
        sta bptr
        lda bptr + 1
        adc ysth
        sta bptr + 1
        jmp @xl
@done:  rts
@ymaj:  lda ldya                ; y-major
        lsr a
        sta lerr
        ldx ldya
@yl:    lda (bptr), y
        ora pmask
        sta (bptr), y
        txa
        beq @done
        dex
        lda bptr
        clc
        adc ystl
        sta bptr
        lda bptr + 1
        adc ysth
        sta bptr + 1
        lda lerr
        sec
        sbc ldxa
        sta lerr
        bcs @yl
        adc ldya
        sta lerr
        lsr pmask
        bcc @yl
        ror pmask
        iny
        jmp @yl

        .segment "RODATA"
pixmask:   .byte $80, $40, $20, $10, $08, $04, $02, $01
band_hi_t: .byte >BAND_A, >BAND_B
band_rlo:
        .repeat 64, I
        .byte <(I * 40)
        .endrep
band_rhi:
        .repeat 64, I
        .byte >(I * 40)
        .endrep
ray_dx: .byte 0, 3, 4, 3, 0, $FD, $FC, $FD
ray_dy: .byte $FE, $FF, 0, 1, 2, 1, 0, $FF
        .include "model.inc"
        .segment "CODE"
