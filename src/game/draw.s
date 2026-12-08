; draw.s - charset install, cell compositor and screen output for both
; screens. A "world column" wc is 0..79 (VDC column) or 80..119 (VIC
; column wc-80). Every playfield cell (rows 3..24) is composed from layers:
;   shell > fx (explosion / splash) > object map > trail dots > terrain/sky.
; Layer arrays are 128 bytes per row, page aligned: offset = row*128 + wc.

; ------------------------------------------------------------ init
; init_gfx: charset to VIC ($C800) and VDC ($2000), VIC bank 3, VDC setup.
; Must run from below $4000 (character ROM is switched in).
init_gfx:
        ; custom glyphs 64..255 -> VCHR+$200..$7FF
        lda #<glyphs
        sta gp
        lda #>glyphs
        sta gp+1
        lda #<(VCHR+$200)
        sta gq
        lda #>(VCHR+$200)
        sta gq+1
        ldx #6                  ; 6 pages = 192 glyphs
        ldy #0
:       lda (gp),y
        sta (gq),y
        iny
        bne :-
        inc gp+1
        inc gq+1
        dex
        bne :-
        ; VIC: bank 3, screen $C000, charset $C800
        lda CIA2_PRA
        and #$FC
        sta CIA2_PRA
        lda #$02
        sta VIC_MEMPTR
        lda #$1B
        sta VIC_CR1
        lda #$08
        sta VIC_CR2
        lda #0
        sta VIC_SPREN
        lda #C_SKY
        sta VIC_BG0
        lda #COL_BLACK
        sta VIC_BORDER
        lda #>VSCR
        sta vicscr
        ; VDC
        jsr vdc_basic_init
        lda #$F0 | RGBI_DKBLUE  ; fg white, background dark blue (the sky)
        ldx #26
        jsr vdc_wreg
        ; charset: 256 glyphs, 8 rows + 8 blank rows each, at $2000
        lda #$20
        ldy #$00
        jsr vdc_setaddr
        lda #<VCHR
        sta gp
        lda #>VCHR
        sta gp+1
        ldx #0                  ; glyph counter (256)
@g:     ldy #0
:       lda (gp),y
        jsr vdc_put
        iny
        cpy #8
        bne :-
        lda #0
:       jsr vdc_put
        iny
        cpy #16
        bne :-
        lda gp
        clc
        adc #8
        sta gp
        bcc :+
        inc gp+1
:       inx
        bne @g
        rts

; ------------------------------------------------------------ compose
; compose: X = wc, Y = row (3..24) -> A = glyph, ccol = VIC colour.
; Preserves nothing but cwc / crow are set.
compose:
        stx cwc
        sty crow
        ; shell
        lda sh_mask
        beq @nosh
        cpx sh_wc
        bne @nosh
        cpy sh_row
        bne @nosh
        lda #C_SHELL
        sta ccol
        lda sh_mask
        ora #G_SHELLQ
        rts
@nosh:  ; fx cells
        ldx fx_n
        beq @nofx
@fl:    dex
        lda fx_wc,x
        cmp cwc
        bne @fn
        lda fx_row,x
        cmp crow
        bne @fn
        lda fx_c
        sta ccol
        lda fx_g
        rts
@fn:    txa
        bne @fl
@nofx:  ; layer offset
        lda crow
        lsr
        sta crh
        lda #0
        ror
        ora cwc
        sta cp
        lda crh
        clc
        adc #>OBJG
        sta cp+1
        ldy #0
        lda (cp),y
        beq @noobj
        tax
        lda cp+1
        clc
        adc #>(OBJC-OBJG)
        sta cp+1
        lda (cp),y
        sta ccol
        txa
        rts
@noobj: ; trails: A over B unless only B or B is the latest shooter
        lda crh
        clc
        adc #>TRA
        sta cp+1
        lda (cp),y
        sta ctra
        lda crh
        clc
        adc #>TRB
        sta cp+1
        lda (cp),y
        beq @onlya
        ldx #C_TRAILB
        stx ccol
        ldx ctra
        beq @trb
        ldx lastshooter
        bne @trb
        ldx #C_TRAILA
        stx ccol
@trb:   ora ctra
        ora #G_QUAD
        rts
@onlya: lda ctra
        beq @terr
        ldx #C_TRAILA
        stx ccol
        ora #G_QUAD
        rts
@terr:  ldx cwc
        ldy crow
        lda rowy,y
        sta cy0
        lda CT,x
        beq @land
        ; water column: surface cell has bottom y0 = WL - 8
        lda cy0
        cmp #WL
        bcs @sky
        lda #C_WATER
        sta ccol
        lda cy0
        cmp #WL-8
        bne :+
        txa
        clc
        adc wavep
        and #1
        clc
        adc #G_WAVE1
        rts
:       lda #G_DEEP
        rts
@land:  lda H,x
        sec
        sbc cy0
        bcc @sky
        beq @sky
        cmp #8
        bcc @top
        bne @earth
@top:   ldx #C_GRASS
        stx ccol
        clc
        adc #G_TOP1-1
        rts
@earth: lda #C_EARTH
        sta ccol
        txa
        eor crow
        and #1
        clc
        adc #G_EARTH
        rts
@sky:   lda #C_HUD
        sta ccol
        lda #$20
        rts

; ------------------------------------------------------------ output
; draw_cell: X = wc, Y = row. Composes and writes one cell.
draw_cell:
        ; cells under the open firing table are not drawn
        lda tb_vis
        beq @draw
        cpy #TB_R0
        bcc @draw
        cpy #TB_R1+1
        bcs @draw
        cpx #80
        bcs @vic
        lsr                     ; VDC box open? (bit 0)
        bcc @draw
        txa
        sec
        sbc tb_vc0
        cmp #40
        bcs @draw
        rts
@vic:   and #2
        beq @draw
        rts
@draw:  jsr compose
        ldx cwc
        ldy crow
        ; fall through
; out_cell: A = glyph, ccol = colour, X = wc, Y = row. Preserves X, Y.
out_cell:
        sta cg
        stx owc
        sty orow
        cpx #80
        bcs @vic
        txa
        clc
        adc row80lo,y
        sta oa
        lda row80hi,y
        adc #0
        sta oa+1
        ldy oa
        jsr vdc_setaddr
        lda cg
        jsr vdc_put
        lda oa+1
        clc
        adc #$08
        ldy oa
        jsr vdc_setaddr
        ldx ccol
        lda vic2rgbi,x
        jsr vdc_put
        ldx owc
        ldy orow
        rts
@vic:   txa
        sec
        sbc #80
        clc
        adc row40lo,y
        sta op
        sta oc
        lda row40hi,y
        adc #0
        pha
        clc
        adc #>VSCR
        sta op+1
        pla
        clc
        adc #>COLRAM
        sta oc+1
        ldy #0
        lda cg
        sta (op),y
        lda ccol
        sta (oc),y
        ldx owc
        ldy orow
        rts

; redraw_rows: A = first row, X = last row (both >= 3). Both screens.
redraw_rows:
        sta rr
        stx rrend
@row:   ldx #0
@v:     ldy rr
        jsr compose
        ldx cwc
        sta vbg,x
        ldy ccol
        lda vic2rgbi,y
        sta vba,x
        inx
        cpx #80
        bne @v
        ldy rr
        lda row80lo,y
        sta oa
        lda row80hi,y
        sta oa+1
        ldy oa
        jsr vdc_setaddr
        ldx #0
:       lda vbg,x
        jsr vdc_put
        inx
        cpx #80
        bne :-
        lda oa+1
        clc
        adc #$08
        ldy oa
        jsr vdc_setaddr
        ldx #0
:       lda vba,x
        jsr vdc_put
        inx
        cpx #80
        bne :-
        ldx #80
@i:     ldy rr
        jsr compose
        ldx cwc
        ldy crow
        jsr out_cell
        inx
        cpx #NCOL
        bne @i
        lda rr
        cmp rrend
        inc rr
        bcc @row
        rts

; redraw_vic_rows / redraw_vdc_rows: A = first, X = last row, one screen
redraw_vic_rows:
        sta rr
        stx rrend
@row:   ldx #80
:       ldy rr
        jsr compose
        ldx cwc
        ldy crow
        jsr out_cell
        inx
        cpx #NCOL
        bne :-
        lda rr
        cmp rrend
        inc rr
        bcc @row
        rts
redraw_vdc_rows:
        sta rr
        stx rrend
@row:   ldx #0
:       ldy rr
        jsr compose
        ldx cwc
        ldy crow
        jsr out_cell
        inx
        cpx #80
        bne :-
        lda rr
        cmp rrend
        inc rr
        bcc @row
        rts

; draw_col: X = wc, rows 3..24
draw_col:
        ldy #3
:       stx dcx
        sty dcy
        jsr draw_cell
        ldx dcx
        ldy dcy
        iny
        cpy #25
        bne :-
        rts

; sep_cell: X = wc, A = glyph, on the HUD separator row 2
sep_cell:
        ldy #C_SEP
        sty ccol
        ldy #2
        jmp out_cell

; draw_sep: whole separator row on both screens
draw_sep:
        ldx #0
:       lda #G_SEP
        jsr sep_cell
        inx
        cpx #NCOL
        bne :-
        rts

; ------------------------------------------------------------ layers
; layer_off: X = wc, Y = row -> cp = OBJG offset pointer (cp+1 = OBJG page)
; and crh = row >> 1. Preserves X, Y.
layer_off:
        tya
        lsr
        sta crh
        lda #0
        ror
        stx cp
        ora cp
        sta cp
        lda crh
        clc
        adc #>OBJG
        sta cp+1
        rts

; obj_put: X = wc, Y = row, A = glyph (0 = clear), ocol = colour.
; Sets the object layer and redraws the cell. Preserves X, Y.
obj_put:
        sta og
        jsr layer_off
        sty orow2
        ldy #0
        lda og
        sta (cp),y
        lda cp+1
        clc
        adc #>(OBJC-OBJG)
        sta cp+1
        lda ocol
        sta (cp),y
        ldy orow2
        stx owc2
        jsr draw_cell
        ldx owc2
        ldy orow2
        rts

; obj_get: X = wc, Y = row -> A = object glyph (0 = none). Preserves X, Y.
obj_get:
        jsr layer_off
        sty orow2
        ldy #0
        lda (cp),y
        ldy orow2
        rts

; clear_layers: object map and both trails zeroed
clear_layers:
        lda #0
        tay
        ldx #>OBJG
        jsr @pg
        ldx #>OBJC
        jsr @pg
        ldx #>TRA
        jsr @pg
        ldx #>TRB
@pg:    stx cp+1
        sty cp
        ldx #13                 ; 13 pages >= 3200 bytes
:       sta (cp),y
        iny
        bne :-
        inc cp+1
        dex
        bne :-
        rts

; clear_trail: X = side. Clears that side's trail, redrawing changed cells.
clear_trail:
        lda trbase,x
        sta ctp
        lda #3
        sta ctr
@row:   lda ctr
        lsr
        clc
        adc ctp
        sta cq+1
        lda ctr
        lsr
        lda #0
        ror
        sta cq
        ldx #0
@c:     ldy #0
        txa
        ora cq
        sta cq
        lda (cq),y
        beq @n
        lda #0
        sta (cq),y
        stx ctx
        ldy ctr
        jsr draw_cell
        ldx ctx
@n:     lda cq
        and #$80
        sta cq
        inx
        cpx #NCOL
        bne @c
        inc ctr
        lda ctr
        cmp #25
        bne @row
        rts
trbase: .byte >TRA, >TRB

; trail_add: X = side, uses sh_wc / sh_row / sh_mask (the new dot)
trail_add:
        lda trbase,x
        sta ctp
        ldx sh_wc
        ldy sh_row
        jsr layer_off
        lda crh
        clc
        adc ctp
        sta cp+1
        ldy #0
        lda (cp),y
        ora sh_mask
        sta (cp),y
        rts

rowy:
.repeat 25, I
        .byte <((24-I)*8)
.endrepeat
