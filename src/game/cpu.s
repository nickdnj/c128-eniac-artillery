; cpu.s - the computer gunner. It reads its own firing table like a human
; would: picks a charge, finds the two table rows that bracket the target
; range, interpolates the elevation, then corrects from where the last
; shell landed. A small random error on the first shots of a round.

; cpu_dist: cd = |gx1 - gx0| (units)
cpu_dist:
        lda gxl+1
        sec
        sbc gxl
        sta cd
        lda gxh+1
        sbc gxh
        sta cd+1
        rts

; cpu_round: X = side, at its first shot of a round
cpu_round:
        lda #0
        sta cpu_corr,x
        sta cpu_corrh,x
        sta cpu_hi,x
        jsr cpu_dist
        ; charge = 40 + D/5
        lda cd
        sta num
        lda cd+1
        sta num+1
        lda #5
        stx cx
        jsr div8
        ldx cx
        lda num
        clc
        adc #40
        cmp #100
        bcc :+
        lda #99
:       sta cpu_chg,x
        rts

; cpu_solve: X = side, table ready -> A = elevation 1..89, or 0 when the
; charge is too small (cpu_chg was raised; recompute the table).
cpu_solve:
        stx cx
        jsr cpu_dist
        ; D' = D - corr, clamped to 8..400
        sec
        lda cd
        sbc cpu_corr,x
        sta tdp
        lda cd+1
        sbc cpu_corrh,x
        sta tdp+1
        bmi @low
        bne :+
        lda tdp
        cmp #8
        bcs @dok
@low:   lda #8
        sta tdp
        lda #0
        sta tdp+1
        beq @dok
:       cmp #>400
        bcc @dok
        lda tdp
        cmp #<400
        bcc @dok
        lda #<400
        sta tdp
        lda #>400
        sta tdp+1
@dok:   ; ranges into rr8[] (negative -> 0)
        ldy #0
:       lda tb_rng+1,y
        bpl :+
        lda #0
        sta rr8,y
        sta rr8+1,y
        beq :++
:       sta rr8+1,y
        lda tb_rng,y
        sta rr8,y
:       iny
        iny
        cpy #16
        bne :---
        ldx cx
        lda cpu_hi,x
        beq @lowarc
        jmp @hiarc
@lowarc:
        ; D' below the 10 degree range: a = 10 * D' / R0 (at least 1)
        ldy #0
        jsr cmp_d_r             ; C = 1 if D' >= R[y]
        bcs @lscan
        lda tdp
        sta num
        lda tdp+1
        sta num+1
        jsr mul10
        lda rr8
        sta den
        lda rr8+1
        sta den+1
        jsr div16
        lda num
        bne :+
        lda #1
:       jmp @jit
@lscan: ldy #0                  ; rows 0..3 (10..40 degrees)
@ls:    iny
        iny
        jsr cmp_d_r
        bcc @lfound             ; D' < R[i+1]
        cpy #8                  ; reached 50 deg row (index 4)?
        bne @ls
        ; beyond the 50 degree range: more charge if possible
        ldx cx
        lda cpu_chg,x
        cmp #99
        bcs @max
        clc
        adc #12
        cmp #100
        bcc :+
        lda #99
:       sta cpu_chg,x
        lda #0
        rts
@max:   lda #45
        jmp @jit
@lfound:
        ; between row y/2-1 and y/2: a = 10*(i+1) + 10*(D'-R_i)/(R_{i+1}-R_i)
        sty yi2
        sec
        lda tdp
        sbc rr8-2,y
        sta num
        lda tdp+1
        sbc rr8-1,y
        sta num+1
        jsr mul10
        sec
        lda rr8,y
        sbc rr8-2,y
        sta den
        lda rr8+1,y
        sbc rr8-1,y
        sta den+1
        jsr div16
        lda yi2
        lsr                     ; i+1
        sta wtmp
        asl
        asl
        adc wtmp
        asl                     ; *10
        clc
        adc num
        jmp @jit
@hiarc: ; rows 4..7 (50..80 degrees), ranges falling
        ldy #8
        jsr cmp_d_r
        bcc :+
        lda #46                 ; farther than the 50 degree range
        jmp @jit
:       ldy #14
        jsr cmp_d_r
        bcs :+
        lda #85                 ; closer than the 80 degree range
        jmp @jit
:       ldy #8
@hs:    iny
        iny
        jsr cmp_d_r
        bcc @hs                 ; D' < R[i+1]: keep going
        ; R[i] > D' >= R[i+1], i = y/2 - 1
        sty yi2
        sec
        lda rr8-2,y
        sbc tdp
        sta num
        lda rr8-1,y
        sbc tdp+1
        sta num+1
        jsr mul10
        sec
        lda rr8-2,y
        sbc rr8,y
        sta den
        lda rr8-1,y
        sbc rr8+1,y
        sta den+1
        jsr div16
        lda yi2
        lsr
        sta wtmp
        asl
        asl
        adc wtmp
        asl
        clc
        adc num
@jit:   ; random error: first shot +-0..7, second +-0..3, third +-0..1
        sta ca
        ldx cx
        lda shots,x
        cmp #3
        bcs @clamp
        jsr rng8
        ldy shots,x
        and jmask,y
        sta wtmp
        jsr rng8
        bmi :+
        lda ca
        clc
        adc wtmp
        sta ca
        jmp @clamp
:       lda ca
        sec
        sbc wtmp
        sta ca
@clamp: lda ca
        bmi :+
        beq :+
        cmp #90
        bcc :++
        lda #89
        bne :++
:       lda #1
:       rts
jmask:  .byte 7, 3, 1

; cmp_d_r: C = 1 if D' >= rr8[y] (16 bit unsigned). Preserves Y.
cmp_d_r:
        lda tdp
        cmp rr8,y
        lda tdp+1
        sbc rr8+1,y
        rts

; div16: num (16) / den (16) -> num (quotient, small). den 0 -> num = 0.
div16:
        lda den
        ora den+1
        bne :+
        sta num
        sta num+1
        rts
:       lda #0
        sta rem
        sta rem+1
        ldx #16
:       asl num
        rol num+1
        rol rem
        rol rem+1
        lda rem
        sec
        sbc den
        tay
        lda rem+1
        sbc den+1
        bcc :+
        sta rem+1
        sty rem
        inc num
:       dex
        bne :--
        rts

; cpu_learn: X = side after a miss. err = (landing - target) * dir.
; Long shots aim shorter next time; a low shot that falls far short (a
; ridge in the way) switches to the high arc.
cpu_learn:
        stx cx
        sec
        lda cx_xi
        sbc gxl+1
        sta cerr
        lda cx_xi+1
        sbc gxh+1
        sta cerr+1
        cpx #0
        beq :+
        ; side 1 fires left: err = gx0 - xi
        sec
        lda gxl
        sbc cx_xi
        sta cerr
        lda gxh
        sbc cx_xi+1
        sta cerr+1
:       lda last_res
        cmp #R_OUTL
        beq @far
        cmp #R_OUTR
        bne @own
@far:   lda #80                 ; left the map beyond the target: long
        sta cerr
        lda #0
        sta cerr+1
        ldx cx
        lda last_res
        cmp #R_OUTL
        bne :+
        cpx #0
        bne @own
        lda #<-80               ; side 0 shell went off the left: short
        sta cerr
        lda #$FF
        sta cerr+1
        bne @own
:       cpx #1
        bne @own
        lda #<-80
        sta cerr
        lda #$FF
        sta cerr+1
@own:   ldx cx
        lda cpu_hi,x
        bne @add
        ; short by more than a third of the distance: switch to the high arc
        lda cerr+1
        bpl @add
        jsr cpu_dist
        lda cd
        sta num
        lda cd+1
        sta num+1
        lda #3
        jsr div8
        ldx cx
        clc
        lda cerr
        adc num
        lda cerr+1
        adc num+1
        bpl @add
        lda #1
        sta cpu_hi,x
        lda #0
        sta cpu_corr,x
        sta cpu_corrh,x
        rts
@add:   ldx cx
        clc
        lda cpu_corr,x
        adc cerr
        sta cpu_corr,x
        lda cpu_corrh,x
        adc cerr+1
        sta cpu_corrh,x
        rts
