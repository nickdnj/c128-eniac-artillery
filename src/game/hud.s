; hud.s - HUD rows 0-1, firing-table overlay, messages. Text goes through
; lib/screen.s print (pr_mask bit 0 = VIC, bit 1 = VDC).

; ------------------------------------------------------------ helpers
; at2: A = row, X = VIC column, Y = VDC column
at2:
        sta pr_row
        stx pr_col
        sty pr_vcol
        rts

; pdec: print num (16 bit in num/num+1) right-justified, width A
pdec:
        pha
        lda #0
        sta num+2
        pla
        jsr fmt_dec
        jmp print

; pnum8: A = value, X = width
pnum8:
        sta num
        lda #0
        sta num+1
        txa
        jmp pdec

; mul25: num (16 bit) *= 25
mul25:
        lda num
        sta wtmp
        lda num+1
        sta wtmp+1
        ldx #3
:       asl num                 ; *8
        rol num+1
        dex
        bne :-
        lda num
        clc
        adc wtmp
        sta wq
        lda num+1
        adc wtmp+1
        sta wq+1                ; *9
        asl num
        rol num+1               ; *16
        lda num
        clc
        adc wq
        sta num
        lda num+1
        adc wq+1
        sta num+1               ; *25
        rts

; mul10: num (16 bit) *= 10
mul10:
        asl num
        rol num+1
        lda num
        sta wtmp
        lda num+1
        sta wtmp+1
        asl num
        rol num+1
        asl num
        rol num+1
        lda num
        clc
        adc wtmp
        sta num
        lda num+1
        adc wtmp+1
        sta num+1
        rts

; div8: num (16 bit) / A -> num = quotient, A = remainder
div8:
        sta wq
        lda #0
        ldx #16
:       asl num
        rol num+1
        rol
        cmp wq
        bcc :+
        sbc wq
        inc num
:       dex
        bne :--
        rts

; ------------------------------------------------------------ HUD
; hud_all: rows 0-1 on both screens, separator row
hud_all:
        MASK 3
        COLOR C_HUD
        lda #0
        jsr clr_row
        lda #1
        jsr clr_row
        ; VDC row 0
        MASK 2
        COLOR C_GREEN
        lda #0
        ldx #0
        ldy #0
        jsr at2
        PRT "GREEN ARMY"
        COLOR C_HUD
        lda #0
        ldx #0
        ldy #12
        jsr at2
        PRT "WINS "
        lda score
        ldx #1
        jsr pnum8
        PRT " TO "
        lda score+1
        ldx #1
        jsr pnum8
        PRT "   ROUND "
        lda round_no
        ldx #1
        jsr pnum8
        PRT " OF 7   "
        jsr mode_name
        ; VIC row 0
        MASK 1
        COLOR C_TAN
        lda #0
        ldx #0
        ldy #0
        jsr at2
        PRT "TAN ARMY"
        COLOR C_HUD
        lda #0
        ldx #9
        ldy #0
        jsr at2
        lda score+1
        ldx #1
        jsr pnum8
        PRT "-"
        lda score
        ldx #1
        jsr pnum8
        PRT " RND "
        lda round_no
        ldx #1
        jsr pnum8
        ; row 1: conditions (both)
        MASK 2
        lda #1
        ldx #0
        ldy #22
        jsr at2
        jsr p_wind
        PRT " M/S   TEMP "
        jsr p_temp
        PRT " C   ALTITUDE "
        lda aidx
        sta num
        lda #0
        sta num+1
        ldx #250
        jsr mul8x
        lda #5
        jsr pdec
        PRT " M"
        MASK 1
        lda #1
        ldx #20
        ldy #0
        jsr at2
        jsr p_wind
        PRT " "
        jsr p_temp
        PRT "C"
        jsr draw_sep
        ; fall through
hud_turn:
        ; whose turn / shot count, row 0 right; angle/charge row 1 left
        ldx #0
        jsr hud_side
        ldx #1
        ; fall through
hud_side:
        stx hs
        lda hs
        beq :+
        MASK 1
        lda #0
        ldx #24
        ldy #0
        jsr at2
        jmp :++
:       MASK 2
        lda #0
        ldx #0
        ldy #58
        jsr at2
:       ldx hs                  ; a computer-run army: how to take it
        lda human,x
        bne @hum
        COLOR C_HUD
        lda attract
        beq :+
        PRT "DEMO: PRESS FIRE"
        jmp @aim
:       PRT "PRESS FIRE: JOIN"
        jmp @aim
@hum:   lda side
        cmp hs
        bne @wait
        lda turn_on
        beq @wait
        COLOR COL_YELLOW
        PRT "SHOT "
        ldx hs
        lda shots,x
        clc
        adc #1
        ldx #2
        jsr pnum8
        PRT "/10 FIRE "
        jmp @aim
@wait:  COLOR C_DIM
        PRT "     HOLD FIRE  "
@aim:   ; row 1: own angle and charge
        COLOR C_HUD
        lda hs
        beq :+
        MASK 1
        lda #1
        ldx #0
        ldy #0
        jsr at2
        jmp :++
:       MASK 2
        lda #1
        ldx #0
        ldy #0
        jsr at2
:       PRT "ANG "
        ldx hs
        lda aim_ang,x
        ldx #2
        jsr pnum8
        PRT " CHG "
        ldx hs
        lda aim_chg,x
        ldx #2
        jsr pnum8
        ldx hs
        rts

; hud_aim: X = side. Only the angle and charge digits (an aim step;
; hud_side redraws the whole line and costs most of a frame on the VDC)
hud_aim:
        stx hs
        COLOR C_HUD
        lda #1
        sta pr_mask
        lda hs
        bne :+
        lda #2
        sta pr_mask
:       lda #1
        ldx #4
        ldy #4
        jsr at2
        ldx hs
        lda aim_ang,x
        ldx #2
        jsr pnum8
        lda #1
        ldx #11
        ldy #11
        jsr at2
        ldx hs
        lda aim_chg,x
        ldx #2
        jsr pnum8
        ldx hs
        rts

; mul8x: num (16 bit) *= X (8 bit), small values
mul8x:
        stx mB
        lda num
        sta mA
        lda num+1
        sta mA+1
        jsr mul16x8
        lda mP
        sta num
        lda mP+1
        sta num+1
        rts

p_wind:
        lda wind
        beq @calm
        bmi @l
        lda #G_WIND_R
        jsr putc
        lda wind
        jmp @n
@l:     lda #G_WIND_L
        jsr putc
        lda #0
        sec
        sbc wind
@n:     ldx #2
        jmp pnum8
@calm:  PRT "CALM"
        rts

p_temp:
        lda tidx
        sta num
        lda #0
        sta num+1
        ldx #5
        jsr mul8x
        lda num
        sec
        sbc #10
        bpl :+
        eor #$FF
        clc
        adc #1
        pha
        PRT "-"
        pla
        ldx #2
        jmp pnum8
:       ldx #2
        jmp pnum8

mode_name:
        lda mode
        asl
        tax
        lda mnames,x
        pha
        lda mnames+1,x
        tax
        pla
        jmp print
mnames: .word mn0, mn1, mn2, mn3
mn0:    .byte "LAND VS LAND", 0
mn1:    .byte "SEA VS SEA", 0
mn2:    .byte "LAND VS SEA", 0
mn3:    .byte "SEA VS LAND", 0

; clr_row: A = row, clears it on the screens in pr_mask
clr_row:
        ldx #0
        ldy #0
        jsr at2
        PRT "                                        "
        lda pr_mask
        and #2
        beq :+
        lda pr_mask
        pha
        MASK 2
        lda pr_row
        ldx #0
        ldy #40
        jsr at2
        PRT "                                        "
        pla
        sta pr_mask
:       rts

; ------------------------------------------------------------ table
; Overlay rows 4..17. VDC columns 20..59, VIC columns 0..39.
TB_R0 = 3
TB_R1 = TB_R0+11
; tat: A = row, X = offset in the box -> print position on both screens
tat:
        sta pr_row
        stx pr_col
        txa
        clc
        adc tb_vc0
        sta pr_vcol
        rts

; tb_mask: active side -> pr_mask
tb_mask:
        lda side
        beq :+
        MASK 1
        rts
:       MASK 2
        rts

; table_frame: blank box, title, header, target, last shot
table_frame:
        ; VDC: the 40-column box goes on the half away from the Green gun
        ldx #0
        jsr gun_geom
        lda #40
        ldx gwc0
        cpx #36
        bcc :+
        lda #0
:       sta tb_vc0
        lda side
        clc
        adc #1                  ; side 0 -> 1 (VDC bit), side 1 -> 2 (VIC bit)
        sta tb_vis
        lda #TB_R0              ; the box is drawn by table_rows, one row
        sta tb_fr               ; per frame (a whole box at once overran
        rts                     ; the frame on the VDC)

; tf_step: next step of the box. Rows TB_R0..TB_R1 blanked one per call,
; then the text lines and the status.
tf_step:
        jsr tb_mask
        COLOR C_TABLE
        lda tb_fr
        cmp #TB_R1+1
        bcs tf_text
        ldx #0
        jsr tat
        PRT "                                        "
        inc tb_fr
        rts
tf_text:
        bne tf_rest             ; (flags from cmp #TB_R1+1)
        inc tb_fr
        COLOR COL_YELLOW
        lda #TB_R0
        ldx #1
        jsr tat
        PRT "FIRING TABLE"
        COLOR C_TABLE
        lda #TB_R0+1
        ldx #1
        jsr tat
        PRT "ELEV  RANGE M  TIME S  APEX M"
        rts
tf_rest:
        lda tb_fr
        cmp #TB_R1+2
        beq :+
        jmp tf_last
:       inc tb_fr
        COLOR C_TABLE
        ; target line
        lda #TB_R0+10
        ldx #1
        jsr tat
        PRT "TARGET "
        lda gxl+1
        sec
        sbc gxl
        sta num
        lda gxh+1
        sbc gxh
        sta num+1
        jsr mul25
        lda #5
        jsr pdec
        PRT " M  "
        ; height difference enemy - own
        ldx side
        lda side_t,x
        beq :+
        lda #WL
        bne :++
:       lda gy,x
:       sta wtmp
        txa
        eor #1
        tax
        lda side_t,x
        beq :+
        lda #WL
        bne :++
:       lda gy,x
:       sec
        sbc wtmp
        beq @lvl
        bcc @down
        sta num
        PRT "UP "
        jmp @hd
@down:  eor #$FF
        adc #1
        sta num
        PRT "DOWN "
@hd:    lda #0
        sta num+1
        jsr mul10
        lda #1
        jsr fmt_dec_l
        PRT " M"
        jmp @ls
@lvl:   PRT "SAME LEVEL"
@ls:    rts
tf_last:
        cmp #TB_R1+3
        beq :+
        lda #0                  ; last step: the status word
        sta tb_fr
        jmp tb_status
:       inc tb_fr
        COLOR C_TABLE
        lda #TB_R0+11
        ldx #1
        jsr tat
        PRT "LAST SHOT "
        ldx side
        lda ls_kind,x
        bne :+
        PRT "NONE YET"
        rts
:       cmp #LS_LONG
        bne :+
        PRT "LONG "
        jmp @lm
:       cmp #LS_SHORT
        bne :+
        PRT "SHORT "
        jmp @lm
:       PRT "OFF THE MAP"
        jmp tb_status
@lm:    lda ls_m,x
        sta num
        txa
        asl
        tax
        lda ls_m,x
        sta num
        lda ls_m+1,x
        sta num+1
        lda #1
        jsr fmt_dec_l
        PRT " M"
        ; fall through
        rts

; tb_status: header status word
tb_status:
        jsr tb_mask
        lda #TB_R0
        ldx #14
        jsr tat
        COLOR C_TABLE
        PRT "CHARGE "
        lda tb_chg
        ldx #2
        jsr pnum8
        PRT "  "
        lda tb_ready
        beq :+
        COLOR COL_LTGREEN
        PRT "READY    "
        rts
:       COLOR COL_LTRED
        PRT "COMPUTING"
        rts

; fmt_dec_l: print num left-justified (no padding); A ignored
fmt_dec_l:
        lda #0
        sta num+2
        lda #8
        jsr fmt_dec             ; A/X -> 8-char field
        sta sptr
        stx sptr+1
        ldy #0
:       lda (sptr),y
        cmp #$20
        bne :+
        iny
        cpy #7
        bne :-
:       tya
        clc
        adc sptr
        pha
        lda sptr+1
        adc #0
        tax
        pla
        jmp print

bar40:
        ldy #40
        lda #0
        sta wtmp
:       lda #G_HBAR
        sty wtmp+1
        jsr putc
        ldy wtmp+1
        dey
        bne :-
        rts

; table_rows: draw rows that are done (call every frame while aiming;
; prints only new rows plus the marker when complete)
table_rows:
        lda tb_fr
        beq :+
        jmp tf_step             ; the box first
:       lda tb_half
        cmp #2
        bne :+
        lda #0                  ; all 8 rows shown: status and marker
        sta tb_half
        jsr tb_status
        jmp table_mark
:       lda tb_shown
        cmp tb_done
        bcc :+
        rts
:       jsr tb_mask
        COLOR C_TABLE
        ldx tb_shown
        stx tbr
        lda tb_half             ; a row is printed in two halves (two frames)
        beq :+
        txa
        clc
        adc #TB_R0+2
        ldx #15
        jsr tat
        jmp @time
:
        txa
        clc
        adc #TB_R0+2
        ldx #1
        jsr tat
        PRT "  "
        ldx tbr
        lda tb_ang10,x
        ldx #2
        jsr pnum8
        PRT "  "
        ; range m (negative -> 0)
        lda tbr
        asl
        tax
        lda tb_rng+1,x
        bpl :+
        lda #0
        sta num
        sta num+1
        jmp :++
:       sta num+1
        lda tb_rng,x
        sta num
        jsr mul25
:       lda #6
        jsr pdec
        PRT "  "
        lda #1
        sta tb_half
        rts
@time:  ; time s: one step stands for 0.2 s of flight -> steps * 2 tenths
        lda #0
        sta tb_half
        lda tbr
        asl
        tax
        lda tb_steps,x
        asl
        sta num
        lda tb_steps+1,x
        rol
        sta num+1
        lda #10
        jsr div8
        pha
        lda #4
        jsr pdec
        PRT "."
        pla
        ora #$30
        jsr putc
        PRT " "
        lda tbr
        asl
        tax
        lda tb_apex,x
        sta num
        lda tb_apex+1,x
        sta num+1
        jsr mul10
        lda #7
        jsr pdec
        inc tb_shown
        lda tb_shown
        cmp #8
        bne :+
        lda #2
        sta tb_half
:       rts

; table_mark: '>' at the row whose range is nearest the target
table_mark:
        lda gxl+1
        sec
        sbc gxl
        sta tgd
        lda gxh+1
        sbc gxh
        sta tgd+1
        lda #$FF
        sta best
        sta best+1
        lda #0
        sta besti
        ldx #0
@l:     txa
        pha
        asl
        tay
        sec
        lda tb_rng,y
        sbc tgd
        sta wtmp
        lda tb_rng+1,y
        sbc tgd+1
        sta wtmp+1
        bpl :+
        sec
        lda #0
        sbc wtmp
        sta wtmp
        lda #0
        sbc wtmp+1
        sta wtmp+1
:       lda wtmp
        cmp best
        lda wtmp+1
        sbc best+1
        bcs :+
        lda wtmp
        sta best
        lda wtmp+1
        sta best+1
        pla
        pha
        sta besti
:       pla
        tax
        inx
        cpx #8
        bne @l
        jsr tb_mask
        COLOR COL_YELLOW
        lda besti
        clc
        adc #TB_R0+2
        ldx #1
        jsr tat
        lda #'>'
        jmp putc

; table_close: the playfield under the box comes back cell by cell in the
; time left at the end of each frame (table_restore). Redrawing it all at
; once took 0.7 s on the VDC, a pause at every shot.
table_close:
        lda #0
        sta tb_vis
        sta tb_fr
        sta tb_half
        lda #TB_R0
        sta tr_row
        lda side
        bne :+
        lda tb_vc0              ; VDC box: 40 of the 80 columns
        sta tr_c0
        clc
        adc #40
        sta tr_c1
        bne :++
:       lda #80                 ; VIC: world columns 80..119
        sta tr_c0
        lda #120
        sta tr_c1
:       lda tr_c0
        sta tr_col
        lda #1
        sta tr_on
        rts

; table_restore: called by frame_tick when the frame's work is done
table_restore:
        lda tr_on
        beq @x
@l:     jsr tb_age
        cmp #>TR_DEADLINE
        bcs @x
        ldx tr_col
        ldy tr_row
        jsr draw_cell
        inc tr_col
        lda tr_col
        cmp tr_c1
        bcc @l
        lda tr_c0
        sta tr_col
        inc tr_row
        lda tr_row
        cmp #TB_R1+1
        bcc @l
        lda #0
        sta tr_on
@x:     rts

; ------------------------------------------------------------ messages
; msg: string pointer A/X, both screens, row 6, centred by length
MSG_ROW = 6
msg:
        sta sptr
        stx sptr+1
        ldy #0
:       lda (sptr),y
        beq :+
        iny
        bne :-
:       sty wtmp
        lda #40
        sec
        sbc wtmp
        lsr
        tax
        clc
        adc #20
        tay
        lda #MSG_ROW
        jsr at2
        MASK 3
        COLOR COL_YELLOW
        lda sptr
        ldx sptr+1
        jmp print

msg_clear:
        lda #MSG_ROW
        tax
        jmp redraw_rows
