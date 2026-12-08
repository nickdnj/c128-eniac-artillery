; phys.s - fixed-point shell physics, collision, firing-table compute.
; Bit-exact with tools/model/model.c (shell_init, phys_step, collide,
; table_row). x, y: 24 bit, 1/256 unit (px). vx, vy: 24 bit, 1/65536.

; mul16x8: mA (16 bit) * mB (8 bit) -> mP (24 bit). Clobbers A, X, mB.
mul16x8:
        lda #0
        sta mP
        sta mP+1
        sta mP+2
        ldx #8
@l:     asl mP
        rol mP+1
        rol mP+2
        asl mB
        bcc @n
        clc
        lda mP
        adc mA
        sta mP
        lda mP+1
        adc mA+1
        sta mP+1
        bcc @n
        inc mP+2
@n:     dex
        bne @l
        rts

; drag: dv (signed 16) -> dd = sign(dv) * ((|dv| * pk) >> 6)
drag:
        lda dv+1
        php
        bpl :+
        sec
        lda #0
        sbc dv
        sta mA
        lda #0
        sbc dv+1
        sta mA+1
        jmp :++
:       lda dv
        sta mA
        lda dv+1
        sta mA+1
:       lda pk
        sta mB
        jsr mul16x8
        asl mP                  ; >> 6 = << 2 then take bytes 1-2
        rol mP+1
        rol mP+2
        asl mP
        rol mP+1
        rol mP+2
        plp
        bpl :+
        sec
        lda #0
        sbc mP+1
        sta dd
        lda #0
        sbc mP+2
        sta dd+1
        rts
:       lda mP+1
        sta dd
        lda mP+2
        sta dd+1
        rts

; phys_step: one integration step (see model.c phys_step)
phys_step:
        ; dx = drag((vx >> 8) - wv)
        sec
        lda pvx+1
        sbc pwv
        sta dv
        lda pvx+2
        sbc pwv+1
        sta dv+1
        jsr drag
        lda dd
        sta ddx
        lda dd+1
        sta ddx+1
        ; dy = drag(vy >> 8)
        lda pvy+1
        sta dv
        lda pvy+2
        sta dv+1
        jsr drag
        ; vx -= sext(ddx)
        ldx #0
        lda ddx+1
        bpl :+
        dex
:       stx wtmp
        sec
        lda pvx
        sbc ddx
        sta pvx
        lda pvx+1
        sbc ddx+1
        sta pvx+1
        lda pvx+2
        sbc wtmp
        sta pvx+2
        ; vy -= G (= $000B00) + sext(dd)
        sec
        lda pvy+1
        sbc #>G_ACC
        sta pvy+1
        bcs :+
        dec pvy+2
:       ldx #0
        lda dd+1
        bpl :+
        dex
:       stx wtmp
        sec
        lda pvy
        sbc dd
        sta pvy
        lda pvy+1
        sbc dd+1
        sta pvy+1
        lda pvy+2
        sbc wtmp
        sta pvy+2
        ; x += sext(vx >> 8)
        ldx #0
        lda pvx+2
        bpl :+
        dex
:       clc
        lda px
        adc pvx+1
        sta px
        lda px+1
        adc pvx+2
        sta px+1
        txa
        adc px+2
        sta px+2
        ; y += sext(vy >> 8)
        ldx #0
        lda pvy+2
        bpl :+
        dex
:       clc
        lda py
        adc pvy+1
        sta py
        lda py+1
        adc pvy+2
        sta py+1
        txa
        adc py+2
        sta py+2
        rts
.assert <G_ACC = 0 && WORLD_W*256 = $014000, error, "phys_step assumes G_ACC low byte 0"

; shell_init: X = side, uses ang, chg, wind, pk (set by caller), gxl/gxh,
; gy, side_t. Muzzle: land (gx + 4*dir, gy + 8), sea (gx + 6*dir, WL + 16).
shell_init:
        stx pside
        ; speed = charge * SPD
        lda chg
        sta mA
        lda #0
        sta mA+1
        lda #SPD
        sta mB
        jsr mul16x8
        lda mP
        sta pspd
        lda mP+1
        sta pspd+1
        ; vy = speed * SIN8[angle]
        lda pspd
        sta mA
        lda pspd+1
        sta mA+1
        ldy ang
        lda SIN8,y
        sta mB
        jsr mul16x8
        lda mP
        sta pvy
        lda mP+1
        sta pvy+1
        lda mP+2
        sta pvy+2
        ; vx = (speed * SIN8[90 - angle]) >> 1, negated for side 1
        lda pspd
        sta mA
        lda pspd+1
        sta mA+1
        lda #90
        sec
        sbc ang
        tay
        lda SIN8,y
        sta mB
        jsr mul16x8
        lsr mP+2
        ror mP+1
        ror mP
        lda mP
        sta pvx
        lda mP+1
        sta pvx+1
        lda mP+2
        sta pvx+2
        ldx pside
        beq :+
        jsr neg_vx
:       ; wv = wind * WS (WS = 10): (w*8 + w*2), signed 16
        lda wind
        sta pwv
        ldy #0
        cmp #$80
        bcc :+
        dey
:       sty pwv+1
        asl pwv
        rol pwv+1               ; *2
        lda pwv
        sta wtmp
        lda pwv+1
        sta wtmp+1
        asl pwv
        rol pwv+1
        asl pwv
        rol pwv+1               ; *8
        clc
        lda pwv
        adc wtmp
        sta pwv
        lda pwv+1
        adc wtmp+1
        sta pwv+1
        ; muzzle position
        ldx pside
        lda #0
        sta px
        sta py
        sta py+2
        lda side_t,x
        bne @sea
        lda gy,x
        clc
        adc #8
        sta py+1
        lda #4
        bne @mx
@sea:   lda #WL+16
        sta py+1
        lda #6
@mx:    sta wtmp
        cpx #0
        bne @left
        clc
        lda gxl,x
        adc wtmp
        sta px+1
        lda gxh,x
        adc #0
        sta px+2
        rts
@left:  sec
        lda gxl,x
        sbc wtmp
        sta px+1
        lda gxh,x
        sbc #0
        sta px+2
        rts

neg_vx:
        sec
        lda #0
        sbc pvx
        sta pvx
        lda #0
        sbc pvx+1
        sta pvx+1
        lda #0
        sbc pvx+2
        sta pvx+2
        rts

; collide: X = firing side, psteps = steps so far. Returns A = result
; (R_FLYING .. R_LOST) and sets cx_xi/cx_yi (16 bit), cx_col.
collide:
        stx pside
        lda px+2
        bpl :+
        lda #R_OUTL
        rts
:       cmp #2                  ; x >= $014000 (320 units): out right
        bcs @outr
        cmp #1
        bcc @in
        lda px+1
        cmp #$40
        bcc @in
@outr:  lda #R_OUTR
        rts
@in:    lda px+1
        sta cx_xi
        lda px+2
        sta cx_xi+1
        lda py+1
        sta cx_yi
        lda py+2
        sta cx_yi+1
        ; enemy e = 1 - side: box params
        lda pside
        eor #1
        tax
        lda side_t,x
        bne @ship
        lda #G_BOXX
        sta cbx
        lda #G_BOXY
        sta cby
        lda #G_BLAST
        sta cbl
        lda gy,x
        sta cbase
        jmp @dx
@ship:  lda #S_BOXX
        sta cbx
        lda #S_BOXY
        sta cby
        lda #S_BLAST
        sta cbl
        lda #WL
        sta cbase
@dx:    ; cdx = |xi - gx[e]| (16 bit)
        sec
        lda cx_xi
        sbc gxl,x
        sta cdx
        lda cx_xi+1
        sbc gxh,x
        sta cdx+1
        bpl :+
        sec
        lda #0
        sbc cdx
        sta cdx
        lda #0
        sbc cdx+1
        sta cdx+1
:       ; box: cdx <= cbx and cbase <= yi < cbase + cby
        lda cdx+1
        bne @nobox
        lda cbx
        cmp cdx
        bcc @nobox
        lda cx_yi+1
        bne @nobox              ; negative or >= 256
        lda cx_yi
        cmp cbase
        bcc @nobox
        sec
        sbc cbase
        cmp cby
        bcs @nobox
        lda #R_HIT
        rts
@nobox: lda cx_xi
        ldx cx_xi+1
        jsr colof
        sta cx_col
        tax
        ; yi < H[c] ?
        lda cx_yi+1
        bmi @under
        bne @above
        lda cx_yi
        cmp H,x
        bcs @above
@under: lda cdx+1
        bne @miss
        lda cbl
        cmp cdx
        bcc @miss
        lda #R_HIT
        rts
@miss:  lda CT,x
        beq :+
        lda #R_WATER
        rts
:       lda #R_GROUND
        rts
@above: lda psteps+1
        cmp #>MAXSTEPS
        bcc @fly
        bne @lost
        lda psteps
        cmp #<MAXSTEPS
        bcc @fly
@lost:  lda #R_LOST
        rts
@fly:   lda #R_FLYING
        rts

; ------------------------------------------------------------ firing table
; Background compute: table_tick runs integration steps in the time left
; at the end of each frame (called from frame_tick before wait_frame).
; table_start: X = side, A = charge. Rows: elevation 10, 20 .. 80.
TB_MAX = 40                     ; at most this many steps per frame
TB_DEADLINE = $3600             ; and none once the frame is 13824 cycles old
TR_DEADLINE = $3000             ; table_restore: a VDC cell costs up to ~3000 cycles

table_start:
        stx tb_side
        sta tb_chg
        lda #0
        sta tb_row
        sta tb_ready
        sta tb_done
        sta tb_init
        lda #1
        sta tb_on
        jmp tb_rowinit

tb_rowinit:
        ldx tb_row
        lda tb_ang10,x
        sta ang
        lda tb_chg
        sta chg
        ldx tb_side
        jsr kfor
        sta pk
        ldx tb_side
        jsr shell_init
        lda px+1
        sta tb_x0
        lda px+2
        sta tb_x0+1
        lda py+1
        sta tb_my
        lda py+2
        sta tb_my+1
        lda #0
        sta tb_st
        sta tb_st+1
        ; level: land gy, sea WL
        ldx tb_side
        lda side_t,x
        beq :+
        lda #WL
        bne :++
:       lda gy,x
:       sta tb_lvl
        rts
tb_ang10: .byte 10, 20, 30, 40, 50, 60, 70, 80

; tb_time: C = 1 when the frame is TB_DEADLINE cycles old (no time for
; another step before raster line 251). tb_age: A = frame age / 256.
tb_time:
        jsr tb_age
        cmp #>TB_DEADLINE
        rts
tb_age:
        jsr cyc_read
        sta cyc_d
        stx cyc_d+1
        sec
        lda cyc_t0
        sbc cyc_d
        lda cyc_t0+1
        sbc cyc_d+1
        rts

; table_tick: advance the background compute. Returns with tb_ready set
; once all 8 rows are done. Safe to call when idle (tb_on = 0).
table_tick:
        lda tb_on
        bne :+
        rts
:       lda tb_init
        beq :+
        jsr tb_age
        cmp #>TR_DEADLINE
        bcc @init
        rts
@init:  lda #0
        sta tb_init
        jsr tb_rowinit
:       lda #TB_MAX
        sta tb_n
        jsr tb_time
        bcc @step
        rts
@step:  jsr phys_step
        inc tb_st
        bne :+
        inc tb_st+1
:       ; apex: yi > tb_my (signed 16)
        lda tb_my
        cmp py+1
        lda tb_my+1
        sbc py+2
        bvc :+
        eor #$80
:       bpl :+
        lda py+1
        sta tb_my
        lda py+2
        sta tb_my+1
:       ; landed: yi < level
        lda py+2
        bmi @land
        bne @cont
        lda py+1
        cmp tb_lvl
        bcc @land
@cont:  lda tb_st+1
        cmp #>MAXSTEPS
        bcc :+
        lda tb_st
        cmp #<MAXSTEPS
        bcs @land
:       dec tb_n
        beq :+
        jsr tb_time
        bcc @step
:       rts
@land:  ; store row
        lda tb_row
        asl
        tax
        lda tb_st
        sta tb_steps,x
        lda tb_st+1
        sta tb_steps+1,x
        ; range = side 0: xi - x0, side 1: x0 - xi
        lda tb_side
        bne :+
        sec
        lda px+1
        sbc tb_x0
        sta tb_rng,x
        lda px+2
        sbc tb_x0+1
        sta tb_rng+1,x
        jmp :++
:       sec
        lda tb_x0
        sbc px+1
        sta tb_rng,x
        lda tb_x0+1
        sbc px+2
        sta tb_rng+1,x
:       ; apex = tb_my - level
        sec
        lda tb_my
        sbc tb_lvl
        sta tb_apex,x
        lda tb_my+1
        sbc #0
        sta tb_apex+1,x
        inc tb_row
        inc tb_done
        lda tb_row
        cmp #8
        bcs :+
        lda #1                  ; next row: set up at the start of the next
        sta tb_init             ; call (it costs as much as two steps)
        rts
:       lda #0
        sta tb_on
        lda #1
        sta tb_ready
        rts
