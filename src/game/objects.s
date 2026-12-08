; objects.s - guns, ships, army men, explosions, craters, shell sprite.

; gun_geom: X = side -> gwc0 = first column, grow = gun row (the row whose
; bottom is the gun base), gncol = width in columns.
;   land side 0: wc0 = gx/2 - 2,          row = 24 - gy/8, 4 cols
;   land side 1: wc0 = 80 + (gx-164)/4,    row = 24 - gy/8, 2 cols
;   sea  side 0: wc0 = gx/2 - 4,          row 21 (hull) / 20, 8 cols
;   sea  side 1: wc0 = 80 + (gx-168)/4,    row 21 / 20, 4 cols
gun_geom:
        lda side_t,x
        bne @sea
        lda gy,x
        lsr
        lsr
        lsr
        sta wtmp
        lda #24
        sec
        sbc wtmp
        sta grow
        cpx #0
        bne @l1
        lda gxl
        lsr
        sec
        sbc #2
        sta gwc0
        lda #4
        sta gncol
        rts
@l1:    lda gxl+1
        sec
        sbc #164
        sta wtmp
        lda gxh+1
        sbc #0
        lsr
        ror wtmp
        lsr
        ror wtmp
        lda wtmp
        clc
        adc #80
        sta gwc0
        lda #2
        sta gncol
        rts
@sea:   lda #21
        sta grow
        cpx #0
        bne @s1
        lda gxl
        lsr
        sec
        sbc #4
        sta gwc0
        lda #8
        sta gncol
        rts
@s1:    lda gxl+1
        sec
        sbc #168
        sta wtmp
        lda gxh+1
        sbc #0
        lsr
        ror wtmp
        lsr
        ror wtmp
        lda wtmp
        clc
        adc #80
        sta gwc0
        lda #4
        sta gncol
        rts

; barrel_glyph: X = side -> A = barrel glyph for aim_ang[side]
barrel_glyph:
        ldy aim_ang,x
        lda bidx,y
        cpx #0
        bne :+
        clc
        adc #G_BARR0
        rts
:       clc
        adc #G_BARL0
        rts
bidx:
.repeat 91, I
        .byte (I+7)/15
.endrepeat

; place_side: X = side. Puts the gun or ship into the object layer.
place_side:
        stx pls
        jsr gun_geom
        ldx pls
        lda side_t,x
        beq :+
        jmp place_ship
:       lda armycol,x
        sta ocol
        cpx #0
        bne @g1
        ldx gwc0
        ldy grow
        lda #G_GUNB0
        jsr obj_put
        inx
        lda #G_GUNB1
        jsr obj_put
        inx
        lda #G_GUNB2
        jsr obj_put
        inx
        stx gbx
        ldx pls
        jsr barrel_glyph
        ldx gbx
        ldy grow
        jmp obj_put
@g1:    ldx pls
        jsr barrel_glyph
        ldx gwc0
        ldy grow
        jsr obj_put
        inx
        lda #G_GUNBL
        jmp obj_put

; ship layouts (row 21 hull, row 20 deck), B = barrel, 0 = empty
ship0_hull: .byte G_HSTERN, G_HMID, G_HMID, G_HMID, G_HMID, G_HMID, G_HMID, G_HBOW
ship0_deck: .byte 0, G_MAST, 0, G_BRIDGE, G_FUNNEL, 0, G_TURRET, $FF
ship1_hull: .byte G_HBOWL, G_HMID, G_HMID, G_HSTERNL
ship1_deck: .byte $FF, G_TURRETL, G_BRIDGEL, G_FUNNEL

place_ship:
        lda #0
        sta pk2
@c:     ldx pls
        lda #C_SHIP
        sta ocol
        ldy pk2
        cpx #0
        bne :+
        lda ship0_hull,y
        jmp :++
:       lda ship1_hull,y
:       pha
        tya
        clc
        adc gwc0
        tax
        ldy #21
        pla
        jsr obj_put
        ; deck
        ldx pls
        ldy pk2
        cpx #0
        bne :+
        lda ship0_deck,y
        jmp :++
:       lda ship1_deck,y
:       beq @nx
        cmp #$FF
        bne :+
        jsr barrel_glyph
        pha
        lda armycol,x
        sta ocol
        pla
:       pha
        lda pk2
        clc
        adc gwc0
        tax
        ldy #20
        pla
        jsr obj_put
@nx:    inc pk2
        ldx pls
        lda pk2
        cmp gncol
        bne @c
        rts

; update_barrel: X = side. Redraws the barrel for the current aim angle.
update_barrel:
        stx pls
        jsr gun_geom
        ldx pls
        lda armycol,x
        sta ocol
        jsr barrel_glyph
        pha
        ldx pls
        lda side_t,x
        beq @land
        ldy #20
        cpx #0
        bne :+
        lda gwc0
        clc
        adc #7
        tax
        pla
        jmp obj_put
:       ldx gwc0
        pla
        jmp obj_put
@land:  ldy grow
        cpx #0
        bne :+
        lda gwc0
        clc
        adc #3
        tax
        pla
        jmp obj_put
:       ldx gwc0
        pla
        jmp obj_put

; wreck_side: X = side. The destroyed gun / ship becomes wreckage.
wreck_side:
        stx pls
        jsr gun_geom
        lda #C_WRECK
        sta ocol
        lda #0
        sta pk2
:       lda pk2
        clc
        adc gwc0
        tax
        ldy grow
        lda #G_WRECK
        jsr obj_put
        ldx pls
        lda side_t,x
        beq :+
        lda pk2
        clc
        adc gwc0
        tax
        ldy #20
        lda #G_SMOKE2
        jsr obj_put
:       inc pk2
        lda pk2
        cmp gncol
        bne :--
        rts

armycol: .byte C_GREEN, C_TAN

; ------------------------------------------------------------ army men
; Three men per land side walk on the plateau, either side of the gun.

M_WALK = 0
M_COVER = 1
M_RUN = 2
M_CHEER = 3
M_FLAG = 4

; men_init: after place_side for both sides
men_init:
        ldx #NMEN-1
        lda #0
:       sta m_on,x
        dex
        bpl :-
        ldx #0
        jsr men_side
        ldx #1
        ; fall through
men_side:
        stx pls
        lda side_t,x
        beq :+
        rts
:       jsr plat_range          ; wlo/whi, Y = side
        ldx pls
        jsr gun_geom
        ; behind/in-front ranges: [wlo, gwc0-1] and [gwc0+gncol, whi]
        lda pls
        asl                     ; 0 or 2
        clc
        adc pls                 ; man index base 0 or 3
        sta mi
        ; man 0: left range, man 1: left range, man 2: right range
        ldx mi
        jsr man_left
        inx
        jsr man_left
        inx
        lda gwc0
        clc
        adc gncol
        sta m_lo,x
        lda whi
        sta m_hi,x
        lda m_lo,x
        clc
        adc #1
        sta m_wc,x
        lda #1
        sta m_dir,x
        jsr man_common
        ; second man on the left starts further out
        ldx mi
        inx
        lda m_lo,x
        sta m_wc,x
        ldx mi
        jsr man_draw
        inx
        jsr man_draw
        inx
        jmp man_draw
man_left:
        lda wlo
        sta m_lo,x
        lda gwc0
        sec
        sbc #1
        sta m_hi,x
        sta m_wc,x
        lda #$FF
        sta m_dir,x
man_common:
        lda #1
        sta m_on,x
        lda #M_WALK
        sta m_mode,x
        lda #0
        sta m_mt,x
        lda grow
        sta m_row,x
        txa
        asl
        asl
        asl
        adc #9
        sta m_t,x
        lda pls
        sta m_side,x
        rts

; man_glyph: X = man -> A = glyph
man_glyph:
        lda m_mode,x
        cmp #M_COVER
        bne :+
        lda #G_MANEAR
        rts
:       cmp #M_CHEER
        bne :+
        lda frame
        and #16
        beq @w
        lda #G_MANCHR
        rts
:       cmp #M_FLAG
        bne :+
        lda #G_MANFLG
        rts
:       cmp #M_RUN
        bne @w
        lda #G_MANRUN
        rts
@w:     lda m_wc,x
        and #1
        sta wtmp
        lda m_dir,x
        bmi :+
        lda #G_MANR1
        clc
        adc wtmp
        rts
:       lda #G_MANL1
        clc
        adc wtmp
        rts

; man_draw: X = man (preserved)
man_draw:
        lda m_on,x
        beq :+
        stx mx
        ldy m_side,x
        lda armycol,y
        sta ocol
        jsr man_glyph
        ldy m_row,x
        pha
        lda m_wc,x
        tax
        pla
        jsr obj_put
        ldx mx
:       rts

; men_tick: every frame
men_tick:
        ldx #NMEN-1
@m:     lda m_on,x
        beq @nx
        ; mode timer
        lda m_mt,x
        beq :+
        dec m_mt,x
        bne :+
        lda #M_WALK
        sta m_mode,x
        jsr man_draw
:       lda m_mode,x
        cmp #M_COVER
        beq @nx
        cmp #M_FLAG
        beq @nx
        cmp #M_CHEER
        bne :+
        lda frame
        and #15
        bne @nx
        jsr man_draw
        jmp @nx
:       dec m_t,x
        bne @nx
        ; time to step
        lda #20
        ldy m_mode,x
        cpy #M_RUN
        bne :+
        lda #5
:       sta m_t,x
        jsr man_step
@nx:    dex
        bpl @m
        rts

; man_step: X = man. Step one column, turn at the range ends or when the
; next cell is taken. Preserves X.
man_step:
        stx mx
        lda m_wc,x
        clc
        adc m_dir,x
        sta mnext
        cmp m_lo,x
        bcc @turn
        lda m_hi,x
        cmp mnext
        bcc @turn
        ldx mnext
        ldy m_row+0             ; (all men of a side share the gun row)
        ldx mx
        ldy m_row,x
        ldx mnext
        jsr obj_get
        bne @turn2
        ; clear old cell, move, draw
        ldx mx
        lda #0
        sta ocol
        ldy m_row,x
        lda m_wc,x
        tax
        lda #0
        jsr obj_put
        ldx mx
        lda mnext
        sta m_wc,x
        jmp man_draw
@turn2: ldx mx
@turn:  lda #0
        sec
        sbc m_dir,x
        sta m_dir,x
        jmp man_draw

; men_react: X = side whose men react, A = mode, Y = frames
men_react:
        sta mrm
        sty mrt
        stx mrs
        ldx #NMEN-1
:       lda m_on,x
        beq @n
        lda m_side,x
        cmp mrs
        bne @n
        lda mrm
        sta m_mode,x
        lda mrt
        sta m_mt,x
        lda #3
        sta m_t,x
        jsr man_draw
@n:     dex
        bpl :-
        rts

; men_flee: men of both sides within 6 columns of column A run away
men_flee:
        sta mfc
        ldx #NMEN-1
@m:     lda m_on,x
        beq @n
        lda m_wc,x
        sec
        sbc mfc
        bcs :+
        eor #$FF
        adc #1
:       cmp #7
        bcs @n
        ; run away from the impact
        lda m_wc,x
        cmp mfc
        lda #1
        bcs :+
        lda #$FF
:       sta m_dir,x
        lda #M_RUN
        sta m_mode,x
        lda #90
        sta m_mt,x
        lda #2
        sta m_t,x
        jsr man_draw
@n:     dex
        bpl @m
        rts

; ------------------------------------------------------------ fx
; fx_set: A = glyph, Y = colour. Cells already in fx_wc / fx_row / fx_n.
fx_show:
        sta fx_g
        sty fx_c
        ; fall through
fx_redraw:
        ldx fx_n
        beq @x
@l:     dex
        stx fxi
        lda fx_row,x
        tay
        lda fx_wc,x
        tax
        jsr draw_cell
        ldx fxi
        bne @l
@x:     rts

; fx_clear: remove the fx cells and redraw what is under them
fx_clear:
        lda #0
        sta fx_g
        lda fx_n
        pha
        jsr fx_redraw_under
        pla
        lda #0
        sta fx_n
        rts
fx_redraw_under:
        lda fx_n
        sta fxk
        lda #0
        sta fx_n                ; compose no longer sees them
@l:     lda fxk
        beq @x
        dec fxk
        ldx fxk
        lda fx_row,x
        tay
        lda fx_wc,x
        tax
        jsr draw_cell
        jmp @l
@x:     rts

; fx_at_impact: A = world column, Y = row. Up to 4 cells: the cell, the
; cells left and right (same screen), and the cell above.
fx_at:
        sta fxw
        sty fxr
        ldx #0
        lda fxw
        sta fx_wc,x
        lda fxr
        sta fx_row,x
        inx
        lda fxr
        cmp #4
        bcc :+
        lda fxw
        sta fx_wc,x
        lda fxr
        sec
        sbc #1
        sta fx_row,x
        inx
:       lda fxw
        beq :+
        cmp #80
        beq :+
        sec
        sbc #1
        sta fx_wc,x
        lda fxr
        sta fx_row,x
        inx
:       lda fxw
        cmp #79
        beq :+
        cmp #NCOL-1
        beq :+
        clc
        adc #1
        sta fx_wc,x
        lda fxr
        sta fx_row,x
        inx
:       stx fx_n
        rts

; ------------------------------------------------------------ craters
; crater: A = column hit (land). Column -8 px, neighbours (same screen)
; -4 px, floor HLO. Plateau columns and water are never dug.
crater:
        sta crc
        ldy #8
        jsr dig
        lda crc
        beq :+
        cmp #80
        beq :+
        sec
        sbc #1
        ldy #4
        jsr dig
:       lda crc
        cmp #79
        beq :+
        cmp #NCOL-1
        beq :+
        clc
        adc #1
        ldy #4
        jsr dig
:       rts
; dig: A = column, Y = depth
dig:
        sta dgc
        sty dgd
        tax
        lda CT,x
        bne @x                  ; water
        ; protected plateau columns of both land sides
        ldy #1
@p:     lda side_t,y
        bne @np
        tya
        pha
        tax
        jsr plat_range
        pla
        tay
        lda dgc
        cmp wlo
        bcc @np
        lda whi
        cmp dgc
        bcs @x
@np:    dey
        bpl @p
        ldx dgc
        lda H,x
        sec
        sbc dgd
        bcc :+
        cmp #HLO
        bcs :++
:       lda #HLO
:       sta H,x
        jmp draw_col
@x:     rts

; ------------------------------------------------------------ shell
; shell_draw: X = firing side. Plots the shell at (cx_xi, cx_yi): trail
; dot, shell cell, or the above-the-top marker on the separator row.
shell_draw:
        stx sdside
        ; above the top? (yi >= PF_TOP or yi >= 256)
        lda cx_yi+1
        bne @abj
        lda cx_yi
        cmp #PF_TOP
        bcc :+
@abj:   jmp @above
:       jsr mark_off
        ; cell and quadrant bit
        lda cx_xi
        ldx cx_xi+1
        jsr colof
        sta nwc
        lda cx_yi
        lsr
        lsr
        lsr
        sta wtmp
        lda #24
        sec
        sbc wtmp
        sta nrow
        ; qx: VDC xi & 1, VIC ((xi-160) >> 1) & 1
        lda cx_xi+1
        bne @qv
        lda cx_xi
        cmp #160
        bcs @qv
        and #1
        jmp @qy
@qv:    lda cx_xi
        sec
        sbc #160
        lsr
        and #1
@qy:    sta wtmp
        lda cx_yi
        and #7
        cmp #4
        lda #0                  ; top half: qy = 0
        bcs :+
        lda #2                  ; bottom half: qy = 1 -> +2
:       ora wtmp
        tax
        lda qbits,x
        sta nmask
        ; same cell as before?
        lda sh_mask
        beq @new
        lda nwc
        cmp sh_wc
        bne @move
        lda nrow
        cmp sh_row
        bne @move
        lda nmask
        sta sh_mask
        ldx sdside
        jsr trail_add
        ldx sh_wc
        ldy sh_row
        jmp draw_cell
@move:  ; old cell: drop the shell, keep its trail dot
        lda sh_wc
        pha
        lda sh_row
        pha
        lda #0
        sta sh_mask
        pla
        tay
        pla
        tax
        jsr draw_cell
@new:   lda nwc
        sta sh_wc
        lda nrow
        sta sh_row
        lda nmask
        sta sh_mask
        ldx sdside
        jsr trail_add
        ldx sh_wc
        ldy sh_row
        jmp draw_cell
@above: jsr shell_hide
        lda cx_xi
        ldx cx_xi+1
        jsr colof
        cmp mk_wc
        beq @x
        pha
        jsr mark_off
        pla
        sta mk_wc
        tax
        lda #C_SHELL
        sta ccol
        lda #G_MARK
        ldy #2
        jmp out_cell
@x:     rts
qbits:  .byte 1, 2, 4, 8

; shell_hide: remove the shell cell (keeps trails)
shell_hide:
        lda sh_mask
        beq :+
        lda #0
        sta sh_mask
        ldx sh_wc
        ldy sh_row
        jmp draw_cell
:       rts

; mark_off: remove the off-the-top marker
mark_off:
        ldx mk_wc
        cpx #$FF
        beq :+
        lda #G_SEP
        jsr sep_cell
        lda #$FF
        sta mk_wc
:       rts
