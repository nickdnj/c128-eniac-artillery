; world.s - RNG, round generator, conditions, gusts, drag k.
; Bit-exact with tools/model/model.c (gen_round, gust, kfor, colof).

; rng8: J. Metcalf's xorshift16 (7,9,8). Returns A = new hi byte.
; Preserves X, Y.
rng8:
        lda rng+1
        lsr
        lda rng
        ror
        eor rng+1
        sta rng+1
        ror
        eor rng
        sta rng
        eor rng+1
        sta rng+1
        rts

; colof: A/X = xi (lo/hi, 0..319) -> A = world column 0..119. Preserves Y.
colof:
        cpx #0
        bne @vic
        cmp #160
        bcs @vic
        lsr
        rts
@vic:   sec
        sbc #160                ; (xi - 160) < 160: low byte is enough
        lsr
        lsr
        clc
        adc #80
        rts

; cfu: A = column -> wtmp/wtmp+1 = its first world unit. Preserves X, Y.
cfu:
        cmp #80
        bcs :+
        asl
        sta wtmp
        lda #0
        rol
        sta wtmp+1
        rts
:       sec
        sbc #80
        sta wtmp
        lda #0
        sta wtmp+1
        asl wtmp
        rol wtmp+1
        asl wtmp
        rol wtmp+1
        lda wtmp
        clc
        adc #160
        sta wtmp
        bcc :+
        inc wtmp+1
:       rts

; mode -> side types
mode_t0: .byte LAND, SEA, LAND, SEA
mode_t1: .byte LAND, SEA, SEA, LAND

; gen_round: rng = seed (set by caller), mode set. Fills H, CT, gx, gy,
; island, wind, tidx, aidx exactly as model.c gen_round.
gen_round:
        lda rng
        ora rng+1
        bne :+
        inc rng
:       ldx mode
        lda mode_t0,x
        sta side_t
        lda mode_t1,x
        sta side_t+1
        ; h = (40 + (r & 63)) << 8
        jsr rng8
        and #63
        clc
        adc #40
        sta wh+1
        lda #0
        sta wh
        sta ws
        sta ws+1
        sta wxu
        sta wxu+1
        sta wnc                 ; next column to record
        sta wnf                 ; its first unit (16 bit)
        sta wnf+1
@walk:  lda wxu
        and #7
        bne @nos
        ; s = (r - 128) * 2  (signed 16)
        jsr rng8
        sec
        sbc #128                ; signed -128..127
        sta ws                  ; r - 128 as a signed byte: sign-extend
        bpl :+
        lda #$FF
        bne :++
:       lda #0
:       sta ws+1
        asl ws
        rol ws+1
@nos:   ; h += s
        clc
        lda wh
        adc ws
        sta wh
        lda wh+1
        adc ws+1
        sta wh+1
        ; clamp to [HLO<<8, HHI<<8], reverse slope when clamped
        lda wh+1
        bmi @lo                 ; (never negative in range, but be safe)
        cmp #HLO
        bcc @lo
        cmp #HHI
        bcc @ok
        bne @hi
        lda wh
        beq @ok                 ; exactly HHI<<8
@hi:    lda #HHI
        sta wh+1
        lda #0
        sta wh
        beq @neg
@lo:    lda #HLO
        sta wh+1
        lda #0
        sta wh
@neg:   sec
        lda #0
        sbc ws
        sta ws
        lda #0
        sbc ws+1
        sta ws+1
@ok:    ; record F[nc] when xu is its first unit
        lda wxu
        cmp wnf
        bne @nr
        lda wxu+1
        cmp wnf+1
        bne @nr
        ldx wnc
        lda wh+1
        sta FBUF,x
        inx
        stx wnc
        cpx #NCOL
        beq @nr
        txa
        jsr cfu
        lda wtmp
        sta wnf
        lda wtmp+1
        sta wnf+1
@nr:    inc wxu
        bne :+
        inc wxu+1
:       lda wxu+1
        beq @wj
        lda wxu
        cmp #<WORLD_W
        bcs @wd
@wj:    jmp @walk
@wd:
        ; island (sea-sea only)
        lda #0
        sta island
        lda side_t
        and side_t+1            ; SEA = 1
        beq @noisl
        jsr rng8
        and #3
        bne @noisl
        inc island
@noisl: ; columns
        ldx #0
@col:   txa
        jsr cfu                 ; wtmp = u
        ; side = u < 160 ? 0 : 1 ; d = |u - 160|
        lda wtmp
        sec
        sbc #160
        sta wd
        lda wtmp+1
        sbc #0
        bcs @rs                 ; u >= 160
        ; left: d = 160 - u
        lda #160
        sec
        sbc wtmp
        sta wd
        ldy #0
        beq @gs
@rs:    ldy #1                  ; (d = u - 160 < 160, low byte in wd)
@gs:    lda side_t,y
        beq @land
        lda #WL
        sta H,x
        lda #CT_WATER
        sta CT,x
        jmp @isl
@land:  lda FBUF,x
        sta H,x
        lda #CT_LAND
        sta CT,x
        tya
        eor #1
        tay
        lda side_t,y
        beq @isl                ; other side is land: no coast
        ; cap = WL + 4 + d (d < 160 so it fits)
        lda wd
        clc
        adc #WL+4
        cmp H,x
        bcs @isl
        sta H,x
@isl:   lda island
        beq @nx
        lda wd
        cmp #24
        bcs @nx
        ; H = WL + (24 - d) * 2
        lda #24
        sec
        sbc wd
        asl
        clc
        adc #WL
        sta H,x
        lda #CT_LAND
        sta CT,x
@nx:    inx
        cpx #NCOL
        bne @col
        ; guns
:       jsr rng8
        and #63
        cmp #48
        bcs :-
        asl
        clc
        adc #24
        sta gxl
        lda #0
        sta gxh
:       jsr rng8
        and #31
        cmp #24
        bcs :-
        asl
        asl                     ; 0..92
        clc
        adc #200                ; 200..292: carry set when >= 256
        sta gxl+1
        lda #0
        adc #0
        sta gxh+1
        ; gy and plateaus
        ldx #0
        jsr gun_level
        ldx #1
        jsr gun_level
        ; conditions
:       jsr rng8
        and #63
        cmp #41
        bcs :-
        sec
        sbc #20
        sta wind
:       jsr rng8
        and #15
        cmp #11
        bcs :-
        sta tidx
        lda #0
        sta aidx
        lda mode
        bne :++
:       jsr rng8
        and #7
        cmp #7
        bcs :-
        sta aidx
:       rts

; gun_level: X = side. Land: gy = H[colof(gx)] & $F8 (>= HLO), plateau
; columns colof(gx-PLAT)..colof(gx+PLAT-1) set to gy. Sea: gy = WL.
gun_level:
        lda side_t,x
        beq :+
        lda #WL
        sta gy,x
        rts
:       stx wside
        lda gxl,x
        pha
        lda gxh,x
        tax
        pla
        jsr colof
        tay
        lda H,y
        and #$F8
        cmp #HLO
        bcs :+
        lda #HLO
:       ldx wside
        sta gy,x
        jsr plat_range          ; wlo / whi columns
        ldx wlo
:       lda gy,y
        sta H,x
        lda #CT_LAND
        sta CT,x
        inx
        cpx whi
        bcc :-
        beq :-
        ldx wside
        rts

; plat_range: X = side -> wlo = colof(gx-PLAT), whi = colof(gx+PLAT-1),
; Y = side. Clobbers A, X.
plat_range:
        txa
        tay
        lda gxl,y
        sec
        sbc #PLAT
        pha
        lda gxh,y
        sbc #0
        tax
        pla
        jsr colof
        sta wlo
        lda gxl,y
        clc
        adc #PLAT-1
        pha
        lda gxh,y
        adc #0
        tax
        pla
        jsr colof
        sta whi
        rts

; gust: wind += (r in 0..4) - 2, clamped to +-20
gust:
:       jsr rng8
        and #7
        cmp #5
        bcs :-
        sec
        sbc #2
        clc
        adc wind
        bmi @n
        cmp #21
        bcc @s
        lda #20
        bne @s
@n:     cmp #<-20
        bcs @s
        lda #<-20
@s:     sta wind
        rts

; kfor: X = side -> A = drag k = KTAB[tidx*12 + min(11, aidx + gy/25)]
kfor:
        lda gy,x
        ldy #0
:       cmp #25
        bcc :+
        sbc #25
        iny
        bne :-
:       tya
        clc
        adc aidx
        cmp #12
        bcc :+
        lda #11
:       sta wtmp
        lda tidx
        asl
        asl                     ; *4
        sta wtmp+1
        asl                     ; *8
        clc
        adc wtmp+1              ; *12
        adc wtmp
        tay
        lda KTAB,y
        rts
