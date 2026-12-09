; input.s - joysticks (port 1 = Green / VDC, port 2 = Tan / VIC), test
; injection, docent chord. Active-high bits: b0 up b1 down b2 left b3 right
; b4 fire.

; inp_read: once per frame
inp_read:
        lda #$FF
        sta CIA1_PRA
        sta VIC_KBDEXT
        lda CIA1_PRB
        eor #$FF
        and #$1F
        sta hw1
        lda CIA1_PRA
        eor #$FF
        and #$1F
        sta hw2
        lda inj_magic
        cmp #INJ_ON
        bne @hw
        lda inj1
        and #$1F
        sta hw1
        lda inj2
        and #$1F
        sta hw2
@hw:    ldx #1
:       lda hw1,x
        eor joy,x
        and hw1,x
        sta jedge,x
        lda hw1,x
        sta joy,x
        dex
        bpl :-
        ; any input resets the idle counters (title / attract timing)
        lda joy
        ora joy+1
        beq :+
        lda #0
        sta idle
        sta idle+1
        beq :++
:       inc idle
        bne :+
        inc idle+1
:       jsr docent
        ; in a battle, FIRE on a computer-run army's port: that army joins
        ; at the next turn (join_late)
        lda attract
        bne @aj
        lda g_state
        cmp #ST_INTRO
        bcc @nj
        cmp #ST_HIST
        bcs @nj
        ldx #1
@jl:    lda jedge,x
        and #$10
        beq @jn
        lda human,x
        bne @jn
        lda #1
        sta joinreq,x
        jsr click
@jn:    dex
        bpl @jl
@nj:    rts
@aj:
        ; attract: FIRE on either port drops to the title
        lda jedge
        ora jedge+1
        and #$10
        beq :+
        jmp title
:       rts

; docent: CTRL + C= + F1 (restart to title) or + F7 (full reset), held
; 30 frames. The chord cannot come from a port-1 joystick: C= is not a
; joystick line, and the scan is skipped while port 1 shows left, right or
; fire (those lines alias CTRL, F7 and F1).
docent:
        lda inj_magic
        cmp #INJ_ON
        bne :+
        lda inj_keys
        and #3
        jmp @have
:       lda #0
        sta dkey
        lda CIA1_PRB            ; port 1 with no column selected
        eor #$FF
        and #$1C
        bne @none
        lda #$7F                ; column 7: CTRL = b2, C= = b5
        sta CIA1_PRA
        jsr settle
        lda CIA1_PRB
        and #$24
        bne @none
        lda #$FE                ; column 0: F7 = b3, F1 = b4
        sta CIA1_PRA
        jsr settle
        lda CIA1_PRB
        tax
        and #$10
        bne :+
        lda #1
        sta dkey
:       txa
        and #$08
        bne @none2
        lda dkey
        ora #2
        sta dkey
@none2: lda dkey
        cmp #3
        bne @have0
@none:  lda #0
        beq @have
@have0: lda dkey
@have:  ldx #$FF
        stx CIA1_PRA
        cmp #0
        beq @rel
        cmp dk_last
        bne @new
        inc dk_t
        lda dk_t
        cmp #30
        bne @x
        lda dk_last
        cmp #1
        bne :+
        inc dk_count
        jmp title
:       inc dk_count
        jmp cold
@new:   sta dk_last
        lda #0
        sta dk_t
@x:     rts
@rel:   sta dk_last
        sta dk_t
        rts

settle:
        nop
        nop
        nop
        nop
        nop
        nop
        rts

; rep_step: X = side. Returns A = joystick bits to act on this frame
; (direction bits b0-b3 with hold-to-repeat: first press, then after 16
; frames every 4, after 64 frames every frame).
rep_step:
        lda joy,x
        and #$0F
        bne :+
        sta rep_n,x
        rts
:       lda jedge,x
        and #$0F
        beq :+
        lda #16
        sta rep_d,x
        lda #0
        sta rep_n,x
        lda joy,x
        and #$0F
        rts
:       inc rep_n,x
        bne :+
        dec rep_n,x
:       dec rep_d,x
        beq :+
        lda #0
        rts
:       lda rep_n,x
        cmp #64
        lda #4
        bcc :+
        lda #1
:       sta rep_d,x
        lda joy,x
        and #$0F
        rts
