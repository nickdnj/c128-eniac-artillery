; sound.s - SID effects. Voice 1: noise (gun, explosion, splash).
; Voice 2: falling-shell whistle. Voice 3: fanfare and clicks.

snd_init:
        ldx #$18
        lda #0
:       sta SID,x
        dex
        bpl :-
        lda #$0F
        sta SID_VOL
        lda #$08                ; voice 3 pulse width
        sta SID+$11
        rts

; snd_noise: A = freq hi, X = attack/decay, Y = gate frames
snd_noise:
        sta SID+1
        lda #0
        sta SID
        stx SID+5
        lda #$00
        sta SID+6
        lda #$80
        sta SID+4               ; gate off first (retrigger)
        lda #$81
        sta SID+4
        sty n_gate
        rts

sfx_fire:
        lda #$06
        ldx #$09
        ldy #3
        jmp snd_noise
sfx_boom:
        lda #$03
        ldx #$0B
        ldy #4
        jmp snd_noise
sfx_splash:
        lda #$28
        ldx #$09
        ldy #3
        jmp snd_noise

; whistle: starts when the shell starts to fall, pitch slides down
whistle_on:
        lda w_on
        bne :+
        lda #1
        sta w_on
        lda #$38
        sta w_f
        lda #$00
        sta SID+12
        lda #$C0
        sta SID+13
        lda #$11
        sta SID+11
:       rts
whistle_off:
        lda #0
        sta w_on
        lda #$10
        sta SID+11
        rts

; click: short tick on voice 3 (not while the fanfare plays)
click:
        lda f_on
        bne :+
        lda #$40
        sta SID+15
        lda #$00
        sta SID+19
        lda #$00
        sta SID+20
        lda #$10
        sta SID+18
        lda #$11
        sta SID+18
        lda #2
        sta c_gate
:       rts

; fanfare: an original short call, notes (freq hi, frames)
fanfare:
        lda #0
        sta f_i
        lda #1
        sta f_on
        sta f_t
        lda #$09
        sta SID+19
        lda #$A0
        sta SID+20
        rts
fan_notes:
        .byte $11,8, $16,8, $1A,8, $22,20, $1A,8, $22,30, 0

snd_tick:
        lda n_gate
        beq :+
        dec n_gate
        bne :+
        lda #$80
        sta SID+4
:       lda c_gate
        beq :+
        dec c_gate
        bne :+
        lda #$10
        sta SID+18
:       lda w_on
        beq :+
        lda w_f
        sta SID+8
        lda frame
        and #1
        bne :+
        lda w_f
        cmp #$0C
        bcc :+
        dec w_f
:       lda f_on
        beq @x
        dec f_t
        bne @x
        ldx f_i
        lda fan_notes,x
        bne :+
        sta f_on
        lda #$40
        sta SID+18
        rts
:       sta SID+15
        lda fan_notes+1,x
        sta f_t
        inx
        inx
        stx f_i
        lda #$40
        sta SID+18
        lda #$41
        sta SID+18
@x:     rts

snd_off:
        lda #0
        sta SID+4
        sta SID+11
        sta SID+18
        sta w_on
        sta f_on
        sta n_gate
        rts
