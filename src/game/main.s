; main.s - FIRING TABLE: an ENIAC artillery duel for the dual-screen C128.
; Green Army: left monitor (80-col VDC), joystick port 1.
; Tan Army:   right monitor (40-col VIC), joystick port 2.
; One translation unit: the game modules are included below.

.include "hw/c128.inc"
.include "hw/scr.inc"
.include "lib/macros.inc"
.include "glyphs.inc"

.importzp pr_row, pr_col, pr_vcol, pr_color, pr_vattr, pr_mask, vicscr
.importzp num, tmp, sptr, vdc_dead, frame
.import scr_at, scr_vat, set_color, print, printi, putc, fmt_dec
.import cls_vic, cls_vdc, vic2rgbi, row40lo, row40hi, row80lo, row80hi
.import sys_init, wait_frame, ram_vectors, vdc_basic_init, timer_start
.import vdc_setaddr, vdc_put, vdc_wreg, vdc_get
.import glyphs, SIN8, KTAB

; ------------------------------------------------------------ constants
WORLD_W   = 320
NCOL      = 120
PF_TOP    = 176
WL        = 24
HLO       = 16
HHI       = 112
G_ACC     = 2816
SPD       = 19
MAXSTEPS  = 1200
LAND      = 0
SEA       = 1
CT_LAND   = 0
CT_WATER  = 1
G_BOXX    = 5
G_BOXY    = 10
G_BLAST   = 6
S_BOXX    = 9
S_BOXY    = 16
S_BLAST   = 9
PLAT      = 16
NMEN      = 6
R_FLYING  = 0
R_HIT     = 1
R_GROUND  = 2
R_WATER   = 3
R_OUTL    = 4
R_OUTR    = 5
R_LOST    = 6
LS_HIT    = 1
LS_LONG   = 2
LS_SHORT  = 3
LS_OFF    = 4
INJ_ON    = $A5

; states (g_state, for tests)
ST_TITLE  = 1
ST_JOIN   = 2
ST_INTRO  = 3
ST_AIM    = 4
ST_FLIGHT = 5
ST_IMPACT = 6
ST_ROUND  = 7
ST_MATCH  = 8
ST_HIST   = 9
ST_SWEEP  = 10
ST_VDCERR = 11
NTSC_CYC  = 17095             ; CIA phi2 ticks per NTSC frame (263 x 65)

; colours (VIC index; VDC via vic2rgbi)
C_SKY     = COL_BLUE
C_HUD     = COL_WHITE
C_DIM     = COL_LTBLUE
C_SEP     = COL_GREY
C_GRASS   = COL_GREEN
C_EARTH   = COL_BROWN
C_WATER   = COL_LTBLUE
C_GREEN   = COL_LTGREEN
C_TAN     = COL_YELLOW
C_SHIP    = COL_LTGREY
C_WRECK   = COL_DKGREY
C_SHELL   = COL_WHITE
C_TRAILA  = COL_LTGREEN
C_TRAILB  = COL_YELLOW
C_TABLE   = COL_WHITE
C_BOOM    = COL_YELLOW

; memory
VSCR      = $C000               ; VIC screen
VCHR      = $C800               ; VIC charset
TRA       = $7000               ; layer arrays, 13 pages each (25 rows x 128)
TRB       = $7D00
OBJG      = $8A00
OBJC      = $9700
SWBUF     = $A400               ; sweep results ($A400-$BFFF, 896 x 8)
.assert (OBJC - OBJG) & $FF = 0, error

; ------------------------------------------------------------ zero page
.segment "ZEROPAGE"
rng:        .res 2
side:       .res 1
mode:       .res 1
wtmp:       .res 2
wq:         .res 2
mA:         .res 2
mB:         .res 1
mP:         .res 3
dv:         .res 2
dd:         .res 2
ddx:        .res 2
px:         .res 3
py:         .res 3
pvx:        .res 3
pvy:        .res 3
pwv:        .res 2
pk:         .res 1
cp:         .res 2
cq:         .res 2
gp:         .res 2
gq:         .res 2
op:         .res 2
oc:         .res 2
oa:         .res 2

; ------------------------------------------------------------ variables
.segment "BSS"
canary1:    .res 1
side_t:     .res 2
gxl:        .res 2
gxh:        .res 2
gy:         .res 2
wind:       .res 1
tidx:       .res 1
aidx:       .res 1
island:     .res 1
H:          .res NCOL
CT:         .res NCOL
FBUF:       .res NCOL
wh:         .res 2
ws:         .res 2
wxu:        .res 2
wnc:        .res 1
wnf:        .res 2
wd:         .res 1
wlo:        .res 1
whi:        .res 1
wside:      .res 1
pside:      .res 1
pspd:       .res 2
ang:        .res 1
chg:        .res 1
psteps:     .res 2
cx_xi:      .res 2
cx_yi:      .res 2
cx_col:     .res 1
cbx:        .res 1
cby:        .res 1
cbl:        .res 1
cbase:      .res 1
cdx:        .res 2
; firing table
tb_on:      .res 1
tb_ready:   .res 1
tb_done:    .res 1
tb_shown:   .res 1
tb_row:     .res 1
tb_side:    .res 1
tb_chg:     .res 1
tb_n:       .res 1
tb_x0:      .res 2
tb_my:      .res 2
tb_st:      .res 2
tb_lvl:     .res 1
tb_vis:     .res 1              ; b0 VDC box open, b1 VIC box open
tb_vc0:     .res 1              ; VDC box first column (0 or 40)
tr_on:      .res 1              ; playfield under a closed table still being restored
tr_row:     .res 1
tr_col:     .res 1
tr_c0:      .res 1
tr_c1:      .res 1
tb_init:    .res 1              ; table: next row still to be set up
tb_half:    .res 1              ; table row printing: 0 first half, 1 second half, 2 status
tb_fr:      .res 1              ; box drawing: 0 done, else next step (one row per frame)
tb_steps:   .res 16
tb_rng:     .res 16
tb_apex:    .res 16
; draw
cwc:        .res 1
crow:       .res 1
crh:        .res 1
ccol:       .res 1
ctra:       .res 1
cy0:        .res 1
cg:         .res 1
owc:        .res 1
orow:       .res 1
owc2:       .res 1
orow2:      .res 1
og:         .res 1
ocol:       .res 1
rr:         .res 1
rrend:      .res 1
dcx:        .res 1
dcy:        .res 1
ctp:        .res 1
ctr:        .res 1
ctx:        .res 1
vbg:        .res 80
vba:        .res 80
sh_wc:      .res 1
sh_row:     .res 1
sh_mask:    .res 1
mk_wc:      .res 1
fx_n:       .res 1
fx_wc:      .res 4
fx_row:     .res 4
fx_g:       .res 1
fx_c:       .res 1
fxi:        .res 1
fxk:        .res 1
fxw:        .res 1
fxr:        .res 1
wavep:      .res 1
wave_col:   .res 1
lastshooter: .res 1
nwc:        .res 1
nrow:       .res 1
nmask:      .res 1
sdside:     .res 1
; objects
pls:        .res 1
gwc0:       .res 1
grow:       .res 1
gncol:      .res 1
gbx:        .res 1
pk2:        .res 1
mi:         .res 1
mx:         .res 1
mnext:      .res 1
mrm:        .res 1
mrt:        .res 1
mrs:        .res 1
mfc:        .res 1
crc:        .res 1
dgc:        .res 1
dgd:        .res 1
m_on:       .res NMEN
m_wc:       .res NMEN
m_row:      .res NMEN
m_dir:      .res NMEN
m_mode:     .res NMEN
m_mt:       .res NMEN
m_t:        .res NMEN
m_side:     .res NMEN
m_lo:       .res NMEN
m_hi:       .res NMEN
; hud
hs:         .res 1
tbr:        .res 1
tgd:        .res 2
best:       .res 2
besti:      .res 1
; input
hw1:        .res 1              ; hw1, hw2 adjacent
hw2:        .res 1
joy:        .res 2
jedge:      .res 2
rep_n:      .res 2
rep_d:      .res 2
idle:       .res 2
dkey:       .res 1
dk_last:    .res 1
dk_t:       .res 1
; sound
n_gate:     .res 1
c_gate:     .res 1
w_on:       .res 1
w_f:        .res 1
f_on:       .res 1
f_t:        .res 1
f_i:        .res 1
; game
human:      .res 2
joinreq:    .res 2              ; FIRE on a computer-run port: that army joins at the next turn
jfirst:     .res 1              ; join screen: the side that pressed FIRE first
attract:    .res 1
amode:      .res 1
score:      .res 2
round_no:   .res 1
shots:      .res 2
aim_ang:    .res 2
aim_chg:    .res 2
ls_kind:    .res 2
ls_m:       .res 4
turn_on:    .res 1
winner:     .res 1
last_res:   .res 1
cnt:        .res 2
aidle:      .res 2
first_turn: .res 1
; cpu
cpu_corr:   .res 2
cpu_corrh:  .res 2
cpu_hi:     .res 2
cpu_chg:    .res 2
cd:         .res 2
cx:         .res 1
ca:         .res 1
tdp:        .res 2
den:        .res 2
rem:        .res 2
yi2:        .res 1
cerr:       .res 2
rr8:        .res 16
ctarget:    .res 1
; test hooks and counters (poked / read over the VICE monitor)
inj_magic:  .res 1              ; = INJ_ON: inj1 / inj2 / inj_keys replace the hardware
inj1:       .res 1
inj2:       .res 1
inj_keys:   .res 1              ; b0 = CTRL+C=+F1, b1 = CTRL+C=+F7
t_seed:     .res 2              ; non-zero: seed of the next round
t_mode:     .res 1              ; $FF = no override
t_wind:     .res 1              ; $80 = no override
t_sweep:    .res 1              ; = INJ_ON: run the physics sweep (title screen)
sw_a0:      .res 1
sw_a1:      .res 1
sw_c0:      .res 1
sw_c1:      .res 1
sw_wind:    .res 1
sw_k:       .res 1
sw_dir:     .res 1
sw_y0:      .res 1
sw_n:       .res 2
sw_done:    .res 1
g_state:    .res 1
matches:    .res 2
rounds:     .res 2
shots_tot:  .res 2
hits_tot:   .res 2
draws_tot:  .res 2
mdraws:     .res 2
modes_seen: .res 1
dk_count:   .res 1
sp_min:     .res 1
lostc:      .res 1
cyc_t0:     .res 2              ; frame meter: CIA1 timer A when the frame began
cyc_d:      .res 2
cyc_max:    .res 2              ; longest frame (cycles) seen in AIM / FLIGHT
cyc_slow:   .res 2              ; AIM / FLIGHT frames longer than one NTSC frame
cyc_where:  .res 2              ; return address of the frame_tick call that ended the longest frame
t_gen:      .res 1              ; = INJ_ON on the title: rng = t_seed, mode = t_mode, gen_round, k -> t_k0/t_k1
t_k0:       .res 1
t_k1:       .res 1
t_freeze:   .res 1              ; = INJ_ON: the game holds in frame_tick (t_vrow still served)
t_held:     .res 1              ; = INJ_ON while the game is holding (frozen); 0 when running
t_stop:     .res 1              ; b0: freeze at each turn start, b1: freeze when a shell lands
t_vrow:     .res 1              ; non-zero: copy VDC row t_vrow-1 (codes, attributes) to vrbuf
vrbuf:      .res 160
canary2:    .res 1

; ------------------------------------------------------------ start
.segment "CODE"
start:
        sei
        cld
        ldx #$FF
        txs
        lda #MMU_CFG_RAM
        sta MMU_CR
        jsr ram_vectors
        jsr sys_init
        ; clear all variables (BSS is not cleared by the loader)
        lda #<__BSS_RUN__
        sta cp
        lda #>__BSS_RUN__
        sta cp+1
        ldy #0
:       lda #0
        sta (cp),y
        inc cp
        bne :+
        inc cp+1
:       lda cp
        cmp #<BSSEND
        lda cp+1
        sbc #>BSSEND
        bcc :--
        lda #$5A
        sta canary1
        lda #$A5
        sta canary2
        lda #$FF
        sta t_mode
        sta sp_min
        lda #$80
        sta t_wind
        lda #$E1
        sta rng
        lda #$AC
        sta rng+1
        lda #0
        sta vdc_dead
        ; character ROM glyphs 0-63 -> VCHR (ROM in: this must stay below $4000)
        ldx #0
@rom:   lda #MMU_CFG_CHR
        sta MMU_CR
        lda $D000,x
        ldy #MMU_CFG_RAM
        sty MMU_CR
        sta VCHR,x
        lda #MMU_CFG_CHR
        sta MMU_CR
        lda $D100,x
        ldy #MMU_CFG_RAM
        sty MMU_CR
        sta VCHR+$100,x
        inx
        bne @rom
romdone:
        jsr init_gfx
        jsr timer_start         ; frame meter (CIA1 timer A, no interrupts)
cold:
        ldx #$FF
        txs
        lda #MMU_CFG_RAM
        sta MMU_CR
        jsr snd_init
        lda #0
        sta score
        sta score+1
        sta amode
        sta mode
        jmp title
.import __BSS_RUN__, __BSS_SIZE__
.assert romdone < $4000, error, "ROM copy must run below $4000"
BSSEND = __BSS_RUN__ + __BSS_SIZE__

; frame_tick: one frame: wait, input (docent / attract exit), sound,
; army men, waves, background table compute
frame_tick:
        lda g_state             ; the frame's work is done: firing-table
        cmp #ST_INTRO           ; steps fill the time left before line 251
        bcc :+
        cmp #ST_HIST
        bcs :+
        jsr table_restore
        jsr table_tick
:       jsr cyc_end
@fz:    jsr wait_frame
        jsr cyc_read
        sta cyc_t0
        stx cyc_t0+1
        bit vdc_dead
        bpl :+
        jmp vdc_fail
:
        tsx
        cpx sp_min
        bcs :+
        stx sp_min
:       jsr inp_read
        jsr snd_tick
        lda t_vrow
        beq :+
        jsr vdc_readrow
:       lda t_freeze
        cmp #INJ_ON
        bne :+
        sta t_held
        beq @fz                 ; (Z still set by the cmp) -> always
:       lda #0
        sta t_held
        lda g_state
        cmp #ST_INTRO
        bcc @x
        cmp #ST_HIST
        bcs @x
        jsr men_tick
        jsr wave_tick
@x:     rts

; cyc_read: CIA1 timer A (counts down from $FFFF) -> A lo, X hi
cyc_read:
:       ldx CIA1_TAHI
        lda CIA1_TALO
        cpx CIA1_TAHI
        bne :-
        rts

; cyc_restart: the frame meter starts its frame now (after a transition:
; a turn start, a message, a computer solve or the shot setup redraws a
; static screen over several frames, which the meter does not count)
cyc_restart:
        jsr cyc_read
        sta cyc_t0
        stx cyc_t0+1
        rts

; cyc_end: cycles since the frame began -> cyc_d; in AIM and FLIGHT keep
; the longest (cyc_max) and count frames over budget (cyc_slow)
cyc_end:
        jsr cyc_read
        sta cyc_d
        stx cyc_d+1
        sec
        lda cyc_t0
        sbc cyc_d
        sta cyc_d
        lda cyc_t0+1
        sbc cyc_d+1
        sta cyc_d+1
        lda g_state
        cmp #ST_AIM
        beq :+
        cmp #ST_FLIGHT
        bne @x
:       lda cyc_d+1
        cmp #>NTSC_CYC
        bcc @max
        bne @slow
        lda cyc_d
        cmp #<NTSC_CYC
        bcc @max
@slow:  inc cyc_slow
        bne @max
        inc cyc_slow+1
@max:   lda cyc_d
        cmp cyc_max
        lda cyc_d+1
        sbc cyc_max+1
        bcc @x
        lda cyc_d
        sta cyc_max
        lda cyc_d+1
        sta cyc_max+1
        tsx                     ; stack: cyc_end return, frame_tick return
        lda $0103,x
        sta cyc_where
        lda $0104,x
        sta cyc_where+1
@x:     rts

; vdc_fail: the VDC stopped answering (lib/vdc.s timeout). Say so on the
; VIC screen and stay there: no one-screen fallback.
vdc_fail:
        ldx #$FF
        txs
        lda #ST_VDCERR
        sta g_state
        lda #0
        sta attract
        sta inj_magic
        jsr snd_off
        MASK 1
        COLOR COL_YELLOW
        jsr cls_vic
        lda #6
        ldx #2
        ldy #0
        jsr at2
        PRT "FIRING TABLE CANNOT START."
        COLOR COL_WHITE
        lda #9
        ldx #2
        ldy #0
        jsr at2
        PRT "THE 80-COLUMN SCREEN CHIP (THE LEFT"
        lda #10
        ldx #2
        ldy #0
        jsr at2
        PRT "MONITOR) IS NOT ANSWERING."
        lda #13
        ldx #2
        ldy #0
        jsr at2
        PRT "SWITCH THE C128 OFF, WAIT 10 SECONDS,"
        lda #14
        ldx #2
        ldy #0
        jsr at2
        PRT "SWITCH IT ON AND LOAD THE GAME AGAIN."
        lda #16
        ldx #2
        ldy #0
        jsr at2
        PRT "IF THIS SCREEN COMES BACK, PLEASE"
        lda #17
        ldx #2
        ldy #0
        jsr at2
        PRT "TELL A VOLUNTEER."
@hold:  jsr wait_frame
        jmp @hold

; vdc_readrow: test hook, VDC row t_vrow-1 -> vrbuf (80 codes, 80 attrs)
vdc_readrow:
        ldy t_vrow
        dey
        lda row80lo,y
        sta oa
        lda row80hi,y
        sta oa+1
        ldy oa
        jsr vdc_setaddr
        ldx #0
:       jsr vdc_get
        sta vrbuf,x
        inx
        cpx #80
        bne :-
        lda oa+1
        clc
        adc #8
        ldy oa
        jsr vdc_setaddr
        ldx #0
:       jsr vdc_get
        sta vrbuf+80,x
        inx
        cpx #80
        bne :-
        lda #0
        sta t_vrow
        rts

wave_tick:
        lda frame
        and #31
        bne :+
        lda wavep
        eor #1
        sta wavep
:       ldy #3
@l:     ldx wave_col
        inx
        cpx #NCOL
        bcc :+
        ldx #0
:       stx wave_col
        lda CT,x
        beq :+
        sty dcy
        ldy #22
        jsr draw_cell
        ldy dcy
:       dey
        bne @l
        rts

; wait_n: A = frames
wait_n:
        sta cnt
:       jsr frame_tick
        dec cnt
        bne :-
        rts

; cls_both: both screens cleared, layers empty, no shell / fx / men
cls_both:
        lda #0
        sta tr_on               ; the whole screen is redrawn anyway
        jsr snd_off
        MASK 3
        COLOR C_HUD
        jsr cls_vic
        jsr cls_vdc
        jsr clear_layers
        lda #0
        sta sh_mask
        sta fx_n
        ldx #NMEN-1
:       sta m_on,x
        dex
        bpl :-
        lda #$FF
        sta mk_wc
        rts

; ------------------------------------------------------------ title
title:
        ldx #$FF
        txs
        lda #MMU_CFG_RAM
        sta MMU_CR
        lda #ST_TITLE
        sta g_state
        lda #0
        sta attract
        sta tb_on
        sta human
        sta human+1
        sta joinreq
        sta joinreq+1
        sta idle
        sta idle+1
        jsr cls_both
        jsr title_draw
@t:     jsr frame_tick
        ; test hook: physics sweep
        lda t_sweep
        cmp #INJ_ON
        bne :+
        jsr sweep
        jmp title
:       lda t_gen
        cmp #INJ_ON
        bne :+
        lda t_seed
        sta rng
        lda t_seed+1
        sta rng+1
        lda t_mode
        and #3
        sta mode
        jsr gen_round
        ldx #0
        jsr kfor
        sta t_k0
        ldx #1
        jsr kfor
        sta t_k1
        lda #0
        sta t_gen
        sta t_seed
        sta t_seed+1
        sta idle                ; a test hook counts as activity
        sta idle+1
        lda #$FF
        sta t_mode
        jmp @t
:       ; mode with left / right on either joystick
        lda jedge
        ora jedge+1
        tax
        and #$08
        beq :+
        inc mode
        jmp @m
:       txa
        and #$04
        beq @f
        dec mode
@m:     lda mode
        and #3
        sta mode
        jsr click
        jsr title_mode
@f:     lda jedge           ; FIRE: that army plays (both in one frame:
        and #$10                ; two players at once)
        beq :+
        lda #1
        sta human
:       lda jedge+1
        and #$10
        beq :+
        lda #1
        sta human+1
:       lda human
        and human+1
        beq :+
        jmp match               ; both: no join screen needed
:       lda human
        ora human+1
        beq :+
        jmp join
:       lda idle+1
        cmp #>1800              ; 30 s without input: attract
        bcs :+
        jmp @t
:       jmp attract_go

title_draw:
        ; VDC (left): name and how it works
        MASK 2
        COLOR COL_YELLOW
        lda #3
        ldx #0
        ldy #34
        jsr at2
        PRT "FIRING TABLE"
        COLOR C_HUD
        lda #5
        ldx #0
        ldy #27
        jsr at2
        PRT "AN ENIAC ARTILLERY DUEL"
        COLOR C_GREEN
        lda #8
        ldx #0
        ldy #6
        jsr at2
        PRT "GREEN ARMY: THIS SCREEN, JOYSTICK PORT 1.  TAN ARMY: RIGHT SCREEN, PORT 2."
        COLOR C_HUD
        lda #10
        ldx #0
        ldy #6
        jsr at2
        PRT "UP / DOWN   AIM THE GUN HIGHER OR LOWER (ELEVATION 0 TO 90 DEGREES)"
        lda #11
        ldx #0
        ldy #6
        jsr at2
        PRT "LEFT/RIGHT  LESS OR MORE POWDER (CHARGE 20 TO 99)"
        lda #12
        ldx #0
        ldy #6
        jsr at2
        PRT "FIRE        FIRE THE GUN.  HIT THE ENEMY GUN OR SHIP TO WIN THE ROUND."
        lda #14
        ldx #0
        ldy #6
        jsr at2
        PRT "BEFORE EVERY SHOT THE COMPUTER WORKS OUT A FIRING TABLE FOR THE"
        lda #15
        ldx #0
        ldy #6
        jsr at2
        PRT "DAY: WIND, TEMPERATURE, ALTITUDE, STEP BY STEP, THE WAY ENIAC DID IN 1946."
        lda #16
        ldx #0
        ldy #6
        jsr at2
        PRT "READ THE TABLE, PICK YOUR ANGLE, FIRE ACROSS BOTH SCREENS. 3 HITS WIN."
        COLOR COL_YELLOW
        lda #19
        ldx #0
        ldy #13
        jsr at2
        PRT "1 PLAYER: PRESS FIRE.    2 PLAYERS: BOTH PRESS FIRE."
        COLOR C_HUD
        lda #21
        ldx #0
        ldy #9
        jsr at2
        PRT "PLAYING THE COMPUTER? A FRIEND CAN JOIN ANY TIME: PRESS FIRE"
        lda #22
        ldx #0
        ldy #11
        jsr at2
        PRT "ON THE OTHER JOYSTICK, AND THAT ARMY IS YOURS FROM ITS NEXT TURN."
        ; VIC (right)
        MASK 1
        COLOR COL_YELLOW
        lda #3
        ldx #14
        ldy #0
        jsr at2
        PRT "FIRING TABLE"
        COLOR C_HUD
        lda #5
        ldx #8
        ldy #0
        jsr at2
        PRT "AN ENIAC ARTILLERY DUEL"
        COLOR C_TAN
        lda #8
        ldx #3
        ldy #0
        jsr at2
        PRT "TAN ARMY: THIS SCREEN, PORT 2"
        COLOR C_GREEN
        lda #9
        ldx #3
        ldy #0
        jsr at2
        PRT "GREEN ARMY: LEFT SCREEN, PORT 1"
        COLOR C_HUD
        lda #12
        ldx #3
        ldy #0
        jsr at2
        PRT "BATTLEFIELD (LEFT/RIGHT):"
        COLOR COL_YELLOW
        lda #19
        ldx #10
        ldy #0
        jsr at2
        PRT "1 PLAYER: PRESS FIRE"
        lda #21
        ldx #7
        ldy #0
        jsr at2
        PRT "2 PLAYERS: BOTH PRESS FIRE"
        ; fall through
title_mode:
        MASK 1
        COLOR COL_WHITE
        lda #14
        ldx #10
        ldy #0
        jsr at2
        PRT "<               >"
        lda #14
        ldx #12
        ldy #0
        jsr at2
        jmp mode_name

; ------------------------------------------------------------ join
; join: one army has pressed FIRE. The other has 10 s to press FIRE on its
; own joystick (2 players); the first army can press FIRE again to play the
; computer at once. Both screens say so.
JOIN_SECS = 10
join:
        lda #ST_JOIN
        sta g_state
        ldx #0
        lda human
        bne :+
        inx
:       stx jfirst
        lda #JOIN_SECS
        sta cnt+1
        jsr cls_both
        MASK 3
        COLOR COL_YELLOW
        lda #8
        ldx #4
        ldy #24
        jsr at2
        lda jfirst
        bne :+
        PRT "GREEN ARMY IS READY!"
        jmp :++
:       PRT "TAN ARMY IS READY!"
:       COLOR COL_WHITE
        lda #11
        ldx #4
        ldy #24
        jsr at2
        PRT "2 PLAYERS? "
        lda jfirst
        bne :+
        PRT "TAN ARMY: PRESS FIRE"
        lda #12
        ldx #4
        ldy #24
        jsr at2
        PRT "ON JOYSTICK PORT 2 (RIGHT SCREEN)."
        jmp :++
:       PRT "GREEN ARMY: PRESS FIRE"
        lda #12
        ldx #4
        ldy #24
        jsr at2
        PRT "ON JOYSTICK PORT 1 (LEFT SCREEN)."
:       COLOR C_HUD
        lda #15
        ldx #4
        ldy #24
        jsr at2
        PRT "1 PLAYER? PRESS FIRE AGAIN TO"
        lda #16
        ldx #4
        ldy #24
        jsr at2
        PRT "PLAY THE COMPUTER NOW."
@sec:   MASK 3
        COLOR COL_YELLOW
        lda #19
        ldx #4
        ldy #24
        jsr at2
        PRT "THE COMPUTER JOINS IN "
        lda cnt+1
        ldx #2
        jsr pnum8
        PRT " S"
        jsr click
        lda #60
        sta cnt
@f:     jsr frame_tick
        ldx jfirst              ; the first army again: play the computer
        lda jedge,x
        and #$10
        bne @go
        txa
        eor #1
        tax
        lda jedge,x             ; the other army: two players
        and #$10
        beq :+
        lda #1
        sta human,x
        jmp @go
:       dec cnt
        bne @f
        dec cnt+1
        beq @go
        jmp @sec
@go:    lda rng                 ; mix the visitor's timing into the seed
        eor frame
        sta rng
        jmp match

attract_go:
        lda #1
        sta attract
        lda #0
        sta human
        sta human+1
        sta joinreq
        sta joinreq+1
        lda amode
        and #3
        sta mode
        inc amode
        ; fall through

; ------------------------------------------------------------ match
match:
        lda #0
        sta score
        sta score+1
        sta round_no
round:
        lda #ST_INTRO
        sta g_state
        inc round_no
        lda t_seed
        ora t_seed+1
        beq :+
        lda t_seed
        sta rng
        lda t_seed+1
        sta rng+1
        lda #0
        sta t_seed
        sta t_seed+1
:       lda t_mode
        bmi :+
        and #3
        sta mode
:       ldx mode
        lda modebit,x
        ora modes_seen
        sta modes_seen
        jsr gen_round
        lda #0
        sta shots
        sta shots+1
        sta ls_kind
        sta ls_kind+1
        sta turn_on
        sta lastshooter
        lda #45
        sta aim_ang
        sta aim_ang+1
        lda #60
        sta aim_chg
        sta aim_chg+1
        ldx #0
        jsr cpu_round
        ldx #1
        jsr cpu_round
        ; draw the battlefield
        jsr cls_both
        lda #ST_INTRO
        sta g_state
        ldx #0
        jsr place_side
        ldx #1
        jsr place_side
        jsr men_init
        lda #3
        ldx #24
        jsr redraw_rows
        lda round_no
        lsr
        lda #0
        bcs :+
        lda #1
:       sta side                ; odd rounds: Green first
        lda #1
        sta first_turn
        jsr hud_all
        ; intro message
        lda #<m_round
        ldx #>m_round
        jsr msg
        lda round_no
        ldx #1
        jsr pnum8
        PRT ": "
        jsr mode_name
        lda #150
        jsr wait_n
        jsr msg_clear

; ------------------------------------------------------------ turn
turn:
        jsr join_late
        lda #ST_AIM
        sta g_state
        lda first_turn
        bne :+
        jsr gust
:       lda #0
        sta first_turn
        lda t_wind
        cmp #$80
        beq :+
        sta wind
:       lda #1
        sta turn_on
        jsr hud_all
        ; firing table on the gunner's screen
        lda #0
        sta tb_shown
        ldx side
        lda human,x
        bne :+
        lda cpu_chg,x
        sta aim_chg,x
:       lda aim_chg,x
        jsr table_start
        jsr table_frame
        ldx side
        jsr update_barrel
        lda #0
        sta aidle
        sta aidle+1
        jsr cyc_restart
        lda t_stop              ; test hook: hold here at each turn start
        lsr
        bcc :+
        lda #INJ_ON
        sta t_freeze
        jsr frame_tick
:       ldx side
        lda human,x
        beq :+
        jsr aim_human
        jmp fire
:       jsr aim_cpu

; ------------------------------------------------------------ fire
fire:
        lda #ST_FLIGHT
        sta g_state
        lda #0
        sta tb_on
        jsr table_close
        ldx side
        stx lastshooter
        jsr clear_trail
        ldx side
        lda aim_ang,x
        sta ang
        lda aim_chg,x
        sta chg
        jsr kfor
        sta pk
        ldx side
        jsr shell_init
        jsr sfx_fire
        ldx side
        lda #M_COVER
        ldy #40
        jsr men_react
        inc shots_tot
        bne :+
        inc shots_tot+1
:       lda #0
        sta psteps
        sta psteps+1
        jsr cyc_restart
@fl:    jsr frame_tick
        jsr phys_step
        inc psteps
        bne :+
        inc psteps+1
:       ldx side
        jsr collide
        sta last_res
        bne @imp
        ; whistle once falling
        lda pvy+2
        bpl :+
        jsr whistle_on
:       ldx side
        jsr shell_draw
        jmp @fl

; ------------------------------------------------------------ impact
@imp:   lda #ST_IMPACT
        sta g_state
        lda t_stop              ; test hook: hold here when a shell lands
        and #2
        beq :+
        lda #INJ_ON
        sta t_freeze
        jsr frame_tick
:
        jsr whistle_off
        jsr shell_hide
        jsr mark_off
        lda last_res
        cmp #R_LOST
        bne :+
        inc lostc
:       lda last_res
        cmp #R_HIT
        bne @nohit
        jmp hit
@nohit: cmp #R_OUTL
        bcc :+
        jmp offmap
:       ; landed: explosion or splash at the surface cell above the landing
        ldx cx_col
        lda H,x
        lsr
        lsr
        lsr
        sta wtmp
        lda #24
        sec
        sbc wtmp
        tay
        cpy #3
        bcs :+
        ldy #3
:       lda cx_col
        jsr fx_at
        lda last_res
        cmp #R_WATER
        beq @spl
        jsr sfx_boom
        lda cx_col
        jsr men_flee
        jsr boom_anim
        lda cx_col
        jsr crater
        jmp @res
@spl:   jsr sfx_splash
        jsr splash_anim
@res:   jsr miss_result
        jmp after_shot

offmap:
        ldx side
        lda #LS_OFF
        sta ls_kind,x
        lda #<m_off
        ldx #>m_off
        jsr msg
        lda #90
        jsr wait_n
        jsr msg_clear
        jmp after_shot

; miss_result: LONG / SHORT n M from the landing x
miss_result:
        ldx side
        sec
        txa
        eor #1
        tay
        lda cx_xi
        sbc gxl,y
        sta cerr
        lda cx_xi+1
        sbc gxh,y
        sta cerr+1
        cpx #0
        beq :+
        sec
        lda #0
        sbc cerr
        sta cerr
        lda #0
        sbc cerr+1
        sta cerr+1
:       lda #LS_LONG
        ldy cerr+1
        bpl :+
        sec
        lda #0
        sbc cerr
        sta cerr
        lda #0
        sbc cerr+1
        sta cerr+1
        lda #LS_SHORT
:       sta ls_kind,x
        lda cerr
        sta num
        lda cerr+1
        sta num+1
        jsr mul25               ; (uses X)
        lda side
        asl
        tay
        lda num
        sta ls_m,y
        lda num+1
        sta ls_m+1,y
        ; message
        ldx side
        lda ls_kind,x
        cmp #LS_LONG
        bne :+
        lda #<m_long
        ldx #>m_long
        jmp :++
:       lda #<m_short
        ldx #>m_short
:       jsr msg
        lda #1
        jsr fmt_dec_l
        PRT " M"
        lda #90
        jsr wait_n
        jmp msg_clear

after_shot:
        ldx side
        lda human,x
        bne :+
        jsr cpu_learn
:       ldx side
        inc shots,x
        lda shots
        cmp #10
        bcc :+
        lda shots+1
        cmp #10
        bcc :+
        jmp cease
:       lda side
        eor #1
        sta side
        jmp turn

hit:
        ; enemy gun destroyed
        lda side
        eor #1
        tax
        stx winner
        jsr gun_geom
        lda gwc0
        ldy grow
        jsr fx_at
        jsr sfx_boom
        jsr boom_anim
        lda side
        eor #1
        tax
        jsr wreck_side
        jsr sfx_boom
        ldx side
        lda #LS_HIT
        sta ls_kind,x
        inc hits_tot
        bne :+
        inc hits_tot+1
:       lda #<m_hit
        ldx #>m_hit
        jsr msg
        lda #60
        jsr wait_n
        ldx side
        stx winner
        inc score,x
        jmp round_over

cease:
        lda #$FF
        sta winner
        inc draws_tot
        bne :+
        inc draws_tot+1
:       lda #<m_cease
        ldx #>m_cease
        jsr msg
        lda #120
        jsr wait_n

round_over:
        lda #ST_ROUND
        sta g_state
        inc rounds
        bne :+
        inc rounds+1
:       lda #0
        sta turn_on
        lda winner
        bmi @draw
        ; winners cheer, losers wave the white flag
        tax
        lda #M_CHEER
        ldy #0
        jsr men_react
        lda winner
        eor #1
        tax
        lda #M_FLAG
        ldy #0
        jsr men_react
        jsr fanfare
        jsr msg_clear
        lda winner
        bne :+
        lda #<m_gwins
        ldx #>m_gwins
        jmp :++
:       lda #<m_twins
        ldx #>m_twins
:       jsr msg
        jsr hud_all
@draw:  lda #240
        jsr wait_n
        lda score
        cmp #3
        bcs match_over
        lda score+1
        cmp #3
        bcs match_over
        lda round_no
        cmp #7
        bcs match_over
        jmp round

match_over:
        lda score               ; counters first, then the state (tests read both)
        cmp score+1
        bne :+
        inc mdraws
        bne :+
        inc mdraws+1
:       inc matches
        bne :+
        inc matches+1
:       lda #ST_MATCH
        sta g_state
        jsr cls_both
        lda #ST_MATCH
        sta g_state
        MASK 3
        lda score
        cmp score+1
        beq @d
        bcc @t
        COLOR C_GREEN
        lda #<m_gmatch
        ldx #>m_gmatch
        jmp @p
@t:     COLOR C_TAN
        lda #<m_tmatch
        ldx #>m_tmatch
        jmp @p
@d:     lda #<m_dmatch
        ldx #>m_dmatch
@p:     jsr msg
        lda #9
        ldx #12
        ldy #32
        jsr at2
        COLOR C_HUD
        PRT "GREEN "
        lda score
        ldx #1
        jsr pnum8
        PRT "  TAN "
        lda score+1
        ldx #1
        jsr pnum8
        jsr fanfare
        lda #240
        jsr wait_n
        lda #240
        jsr wait_n
        lda attract
        bne history
        jmp title

; ------------------------------------------------------------ history
history:
        lda #ST_HIST
        sta g_state
        jsr cls_both
        MASK 2
        ldx #0
@l:     stx cnt+1
        lda hist_vdc,x
        bmi @vic
        pha
        lda hist_vdc+1,x
        sta sptr
        lda hist_vdc+2,x
        sta sptr+1
        pla
        ldx #0
        ldy #4
        jsr at2
        COLOR C_HUD
        lda sptr
        ldx sptr+1
        jsr print
        ldx cnt+1
        inx
        inx
        inx
        jmp @l
@vic:   MASK 1
        ldx #0
@l2:    stx cnt+1
        lda hist_vic,x
        bmi @w
        pha
        lda hist_vic+1,x
        sta sptr
        lda hist_vic+2,x
        sta sptr+1
        pla
        ldx #1
        ldy #0
        jsr at2
        COLOR C_HUD
        lda sptr
        ldx sptr+1
        jsr print
        ldx cnt+1
        inx
        inx
        inx
        jmp @l2
@w:     lda #210
        jsr wait_n
        lda #210
        jsr wait_n
        lda #210
        jsr wait_n
        lda #210
        jsr wait_n
        jmp attract_go

; join_late: an army whose FIRE was pressed while the computer ran its
; gun is a human army from this turn on
join_late:
        ldx #1
@l:     lda joinreq,x
        beq @n
        lda #0
        sta joinreq,x
        lda #1
        sta human,x
        stx jfirst
        txa
        bne :+
        lda #<m_join0
        ldx #>m_join0
        jmp :++
:       lda #<m_join1
        ldx #>m_join1
:       jsr msg
        jsr click
        lda #90
        jsr wait_n
        jsr msg_clear
        ldx jfirst
@n:     dex
        bpl @l
        rts

; ------------------------------------------------------------ aim
; aim_human: joystick moves the gun; FIRE fires. 45 s idle: computer.
aim_human:
@l:     jsr frame_tick
        ldx side
        jsr rep_step
        beq @nomove
        pha
        lda #0
        sta aidle
        sta aidle+1
        pla
        jsr apply_dir           ; a frame that moves the gun skips the table
        jmp @moved              ; step: both together overran the frame
@nomove:
        jsr table_rows
@moved:
        ldx side
        lda joy,x
        beq :+
        lda #0
        sta aidle
        sta aidle+1
:       lda jedge,x
        and #$10
        beq :+
        rts
:       inc aidle
        bne :+
        inc aidle+1
:       lda aidle+1
        cmp #>2700              ; 45 s
        bcc @l
        lda aidle
        cmp #<2700
        bcc @l
        ; the computer takes over this side
        ldx side
        lda #0
        sta human,x
        lda #<m_takeover
        ldx #>m_takeover
        jsr msg
        jsr hud_turn
        jsr cyc_restart
        lda #90
        jsr wait_n
        jsr msg_clear
        jsr table_frame
        jsr cyc_restart
        lda #0
        sta tb_shown
        ; fall into aim_cpu
; aim_cpu: the computer reads its table, then walks the gun to the answer
aim_cpu:
        ldx side
        lda cpu_chg,x
        cmp aim_chg,x
        beq @wait
        ; walk the charge
        jsr frame_tick
        jsr frame_tick
        ldx side
        lda cpu_chg,x
        cmp aim_chg,x
        bcc :+
        inc aim_chg,x
        jmp :++
:       dec aim_chg,x
:       jsr hud_aim
        ldx side
        lda aim_chg,x
        cmp cpu_chg,x
        bne aim_cpu
        lda #0
        sta tb_shown
        jsr table_frame
        ldx side
        lda aim_chg,x
        jsr table_start
@wait:  jsr frame_tick
        jsr table_rows
        lda tb_ready
        beq @wait
        lda tb_shown
        cmp #8
        bne @wait
        lda #40
        sta cnt+1
:       jsr frame_tick
        dec cnt+1
        bne :-
        ldx side
        jsr cpu_solve
        pha
        jsr cyc_restart
        pla
        cmp #0
        bne :+
        jmp aim_cpu             ; charge raised: recompute
:       sta ctarget
@walk:  jsr frame_tick
        jsr frame_tick
        ldx side
        lda aim_ang,x
        cmp ctarget
        beq @done
        bcc :+
        dec aim_ang,x
        jmp :++
:       inc aim_ang,x
:       jsr update_barrel
        ldx side
        jsr hud_aim
        jmp @walk
@done:  lda #30
        jmp wait_n

; apply_dir: X = side, A = direction bits
apply_dir:
        sta wtmp+1
        lsr
        bcc :+
        lda aim_ang,x           ; up
        cmp #90
        bcs :+
        inc aim_ang,x
:       lda wtmp+1
        and #2
        beq :+
        lda aim_ang,x           ; down
        beq :+
        dec aim_ang,x
:       lda wtmp+1
        and #$0C
        beq @ang
        and #$04
        beq :+
        lda aim_chg,x           ; left: less charge
        cmp #21
        bcc :+
        dec aim_chg,x
:       lda wtmp+1
        and #$08
        beq :+
        lda aim_chg,x           ; right: more charge
        cmp #99
        bcs :+
        inc aim_chg,x
:       ; charge changed: restart the table
        lda #0
        sta tb_shown
        jsr table_frame
        ldx side
        lda aim_chg,x
        jsr table_start
        ldx side
@ang:   jsr update_barrel
        ldx side
        jsr hud_aim
        jmp click

; ------------------------------------------------------------ fx anims
boom_anim:
        ldx #0
:       stx cnt+1
        lda boomg,x
        ldy boomc,x
        jsr fx_show
        lda #6
        jsr wait_n
        ldx cnt+1
        inx
        cpx #5
        bne :-
        jmp fx_clear
boomg:  .byte G_FLASH, G_BOOM1, G_BOOM2, G_BOOM3, G_BOOM4
boomc:  .byte COL_WHITE, COL_YELLOW, COL_ORANGE, COL_LTRED, COL_GREY
splash_anim:
        ldx #0
:       stx cnt+1
        lda splg,x
        ldy #COL_WHITE
        jsr fx_show
        lda #7
        jsr wait_n
        ldx cnt+1
        inx
        cpx #4
        bne :-
        jmp fx_clear
splg:   .byte G_SPL1, G_SPL2, G_SPL3, G_SPL1

modebit: .byte 1, 2, 4, 8

; ------------------------------------------------------------ sweep (test)
; t_sweep = INJ_ON: for angle sw_a0..sw_a1, charge sw_c0..sw_c1 fly from
; x = 160, y = sw_y0, dir sw_dir (0 right, 1 left), wind sw_wind, k sw_k
; until y < 0 or MAXSTEPS. 8 bytes per run at SWBUF: steps (2), x (3), y (3).
sweep:
        lda #ST_SWEEP
        sta g_state
        lda #0
        sta t_sweep
        sta sw_done
        sta sw_n
        sta sw_n+1
        lda #<SWBUF
        sta gq
        lda #>SWBUF
        sta gq+1
        lda sw_a0
        sta ang
@a:     lda sw_c0
        sta chg
@c:     ; set up like shell_init with a fake gun at x = 160 - / + 4 ...
        lda sw_dir
        sta pside
        lda sw_wind
        sta wind
        lda sw_k
        sta pk
        jsr sw_init
        lda #0
        sta psteps
        sta psteps+1
@s:     jsr phys_step
        inc psteps
        bne :+
        inc psteps+1
:       lda py+2
        bmi @end
        lda psteps+1
        cmp #>MAXSTEPS
        bcc @s
        lda psteps
        cmp #<MAXSTEPS
        bcc @s
@end:   ldy #0
        lda psteps
        sta (gq),y
        iny
        lda psteps+1
        sta (gq),y
        iny
        lda px
        sta (gq),y
        iny
        lda px+1
        sta (gq),y
        iny
        lda px+2
        sta (gq),y
        iny
        lda py
        sta (gq),y
        iny
        lda py+1
        sta (gq),y
        iny
        lda py+2
        sta (gq),y
        lda gq
        clc
        adc #8
        sta gq
        bcc :+
        inc gq+1
:       inc sw_n
        bne :+
        inc sw_n+1
:       lda chg
        cmp sw_c1
        inc chg
        bcs :+
        jmp @c
:       lda ang
        cmp sw_a1
        inc ang
        bcs :+
        jmp @a
:
        lda #1
        sta sw_done
        lda #ST_TITLE
        sta g_state
:       jsr wait_frame          ; hold until the test has read the buffer
        lda sw_done
        bne :-
        rts

; sw_init: shell_init_raw(x0 = 160, y0 = sw_y0, dir, ang, chg, wind, k)
; via shell_init: a temporary "gun" for pside with the muzzle at 160
sw_init:
        ; save the real round geometry
        ldx pside
        lda side_t,x
        pha
        lda gxl,x
        pha
        lda gxh,x
        pha
        lda gy,x
        pha
        lda #LAND
        sta side_t,x
        lda #0
        sta gxh,x
        lda #156                ; muzzle = gx + 4 (side 0)
        cpx #0
        beq :+
        lda #164                ; muzzle = gx - 4 (side 1)
:       sta gxl,x
        lda sw_y0
        sec
        sbc #8
        sta gy,x
        jsr shell_init
        ldx pside
        pla
        sta gy,x
        pla
        sta gxh,x
        pla
        sta gxl,x
        pla
        sta side_t,x
        rts

; ------------------------------------------------------------ texts
m_round:    .byte "ROUND ", 0
m_off:      .byte "THE SHELL FLEW OFF THE MAP!", 0
m_long:     .byte "LONG BY ", 0
m_short:    .byte "SHORT BY ", 0
m_hit:      .byte "DIRECT HIT!", 0
m_cease:    .byte "CEASE FIRE! 10 SHOTS EACH. ROUND DRAWN.", 0
m_gwins:    .byte "GREEN ARMY WINS THE ROUND!", 0
m_twins:    .byte "TAN ARMY WINS THE ROUND!", 0
m_gmatch:   .byte "GREEN ARMY WINS THE BATTLE!", 0
m_tmatch:   .byte "TAN ARMY WINS THE BATTLE!", 0
m_dmatch:   .byte "THE BATTLE IS A DRAW!", 0
m_takeover: .byte "NO ONE THERE? THE COMPUTER TAKES OVER.", 0
m_join0:    .byte "GREEN ARMY JOINS THE BATTLE!", 0
m_join1:    .byte "TAN ARMY JOINS THE BATTLE!", 0

; history card: row, text pointer; $FF ends
hist_vdc:
        .byte 2
        .word h1
        .byte 4
        .word h2
        .byte 5
        .word h3
        .byte 6
        .word h4
        .byte 8
        .word h5
        .byte 9
        .word h6
        .byte 10
        .word h7
        .byte 12
        .word h8
        .byte 13
        .word h9
        .byte 15
        .word h10
        .byte 16
        .word h11
        .byte 18
        .word h12
        .byte 22
        .word h13
        .byte $FF
h1:  .byte "FIRING TABLE  -  HOW ENIAC HELPED THE GUNNER", 0
h2:  .byte "A GUNNER CANNOT SEE WHERE A SHELL WILL LAND. HE READS A FIRING TABLE:", 0
h3:  .byte "FOR EACH ELEVATION AND CHARGE, HOW FAR THE SHELL GOES. EVERY GUN AND", 0
h4:  .byte "SHELL NEEDED ITS OWN TABLE, WITH CORRECTIONS FOR WIND, AIR AND ALTITUDE.", 0
h5:  .byte "IN WORLD WAR II THE ARMY'S BALLISTIC RESEARCH LABORATORY AT ABERDEEN", 0
h6:  .byte "PROVING GROUND COULD NOT COMPUTE TABLES FAST ENOUGH. TEAMS OF HUMAN", 0
h7:  .byte "'COMPUTERS', MOSTLY WOMEN, WORKED EACH TRAJECTORY OUT BY HAND.", 0
h8:  .byte "ENIAC, BUILT FOR THE ARMY AT THE UNIVERSITY OF PENNSYLVANIA AND SHOWN", 0
h9:  .byte "IN 1946, COULD COMPUTE A TRAJECTORY FASTER THAN THE SHELL FLIES.", 0
h10: .byte "THE METHOD: CUT THE FLIGHT INTO TINY TIME STEPS. EACH STEP, ADD GRAVITY,", 0
h11: .byte "AIR DRAG AND WIND TO THE SPEED, AND THE SPEED TO THE POSITION.", 0
h12: .byte "THIS COMMODORE 128 DOES THE SAME: FIVE STEPS FOR EVERY SECOND OF FLIGHT.", 0
h13: .byte "PRESS FIRE TO PLAY", 0
hist_vic:
        .byte 2
        .word v1
        .byte 5
        .word v2
        .byte 6
        .word v3
        .byte 7
        .word v4
        .byte 9
        .word v5
        .byte 10
        .word v6
        .byte 11
        .word v7
        .byte 13
        .word v8
        .byte 14
        .word v9
        .byte 22
        .word v10
        .byte $FF
v1:  .byte "ENIAC AND THE FIRING TABLE", 0
v2:  .byte "THE TABLE ON YOUR SCREEN IS THE", 0
v3:  .byte "KIND OF TABLE ENIAC WAS BUILT", 0
v4:  .byte "TO COMPUTE FOR ARMY GUNNERS.", 0
v5:  .byte "READ THE RANGE FOR EACH ANGLE,", 0
v6:  .byte "FIND THE TARGET RANGE, AND SET", 0
v7:  .byte "YOUR GUN BETWEEN THE ROWS.", 0
v8:  .byte "THE WIND CHANGES A LITTLE", 0
v9:  .byte "BEFORE EVERY SHOT.", 0
v10: .byte "PRESS FIRE TO PLAY", 0

.include "world.s"
.include "phys.s"
.include "draw.s"
.include "objects.s"
.include "hud.s"
.include "input.s"
.include "sound.s"
.include "cpu.s"
