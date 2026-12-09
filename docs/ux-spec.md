# UX Spec: FIRING TABLE (C128 two-monitor artillery duel)

**Version:** 0.1 | **Date:** 2026-12-08 | **Status:** Fixed for the 2026-12-09 demo | **Source:** `docs/brief.md` (wins on conflicts)
**Tags:** [Proposal] = UX decision made here. [Verify] = check on the real monitors before the show (colours, blink).

**As built (2026-12-08), where the game differs from this spec:** the firing-table box is rows 3-14 (40 columns: the whole VIC width; on the VDC the half away from the Green gun), drawn one row per frame and wiped away cell by cell after FIRE. There is no "STILL THERE?" countdown: at 45 S idle the message is "NO ONE THERE? THE COMPUTER TAKES OVER." and the computer keeps that gun until the battle ends. Messages are on row 6 of both screens; distances are to the nearest 25 M (one world unit), not 10 M. LAST SHOT reads `NONE YET`, `LONG n M`, `SHORT n M` or `OFF THE MAP`. Tan's colour is yellow (orange was too dark on the 1902 palette). Screenshots: `docs/images/`.

**v1.1 (2026-12-09), player selection:** the title says `1 PLAYER: PRESS FIRE` and `2 PLAYERS: BOTH PRESS FIRE` on both screens (plus, on the VDC, that a friend can join any time). After the first FIRE the join screen (both monitors) names the other army's port and screen, says FIRE again plays the computer now, and counts `THE COMPUTER JOINS IN nn S` from 10. Same-frame FIRE on both ports skips the join screen. In a battle, a computer-run army's HUD says `PRESS FIRE: JOIN` (`DEMO: PRESS FIRE` in attract); FIRE on its port makes it human at its next turn, announced `TAN ARMY JOINS THE BATTLE!`. This also lets a gunner taken over after 45 s idle come back.

All text is UPPERCASE (C= screen codes). Mockups are one character per cell. Legend: `#` terrain, `~` water, `=` HUD rule, `.` trail dots, `*` shell, `o` army man, `[=` gun barrel, `X` explosion, `|` and `+` frame cells (inverse in the real thing).
LEFT monitor = VDC 80x25, GREEN ARMY, joystick port 1. RIGHT monitor = VIC 40x25, TAN ARMY, joystick port 2. Together they are one battlefield, VDC = left half of the ground, VIC = right half.

## 1. Principles
1. **One live screen.** The gunner's screen shows the table, the other says HOLD FIRE.
2. **Words first.** Every state says what to do in plain words (kids to veterans). No colour-only cues.
3. **Never stuck.** Every state ends by input or timer. Joystick of the inactive player is ignored.

## 2. Screen flow

```
ATTRACT (CPU v CPU, 4 modes) --match ends--> HISTORY CARD (14 S) --> ATTRACT ...
   | FIRE on either port (any time)
   v
TITLE --FIRE--> JOIN (3 S) --> ROUND INTRO (3 S) --> AIM <--+
                                                     | FIRE |
                  next turn (other side) <-- IMPACT <-- FLIGHT
                                  | hit, or 10 shots each
                                  v
                 ROUND OVER / CEASE FIRE (4 S) --> ROUND INTRO (next round)
                                  | 3 wins, or 7 rounds played
                                  v
                 MATCH OVER (12 S) --> TITLE --(30 S no input)--> ATTRACT
```

- **Join:** FIRE starts that side as human. The other side joins by FIRE within 3 S, else the computer plays it. Count shown on both screens.
- **Idle:** human idle 35 S on their turn: "STILL THERE? 10 9 8..." in HUD row 1. At 45 S the computer takes the side ("COMPUTER TAKES OVER"). FIRE returns control at the next turn [Proposal].
- **Turn start:** FIRE held from the previous turn is ignored until released (no accidental shots).

## 3. HUD (rows 0-2, same on both screens, own army's name on its own screen)

| Row | VIC 40 cols | VDC 80 cols |
|---|---|---|
| 0 | `TAN ARMY  WINS 1  SHOT 3/10 >YOUR TURN<` (turn marker flashes; waiting screen shows `HOLD FIRE`) | `GREEN ARMY  ROUND 3 OF 7  WINS 1 TO 1  SHOT 4/10   MODE LAND-LAND   >YOUR TURN<` |
| 1 | `ANGLE 38  CHARGE 62  WIND << 07  21C` | `ANGLE 52  CHARGE 71   WIND << 07 M/S   TEMP 21 C   ALTITUDE 420 M` |
| 2 | separator `=` across the full width. When a shell is above the top, one cell shows `^` at the shell's column (bright). | same |

WIND arrows `>>` blow toward Tan, `<<` toward Green. Waiting screen row 1 shows the enemy's live ANGLE and CHARGE so spectators can follow.

## 4. AIM: active screen with firing table (VIC, Tan's turn, 40x25)

```
0123456789012345678901234567890123456789
TAN ARMY  WINS 1  SHOT 3/10 >YOUR TURN<
ANGLE 38  CHARGE 62  WIND << 07  21C
========================================
                                        
+--------------------------------------+
| FIRING TABLE   CHARGE 62   READY     |
| ELEV   RANGE M   TIME S   APEX M     |
|  10      1450      8.9       60      |
|  20      2650     16.4      240      |
|  30      3600     22.5      520      |
|  40 >    4200     27.8      900 <    |
|  50      4300     32.0     1380      |
|  60      3900     35.4     1900      |
|  70      3000     37.8     2400      |
|  80      1700     39.2     2800      |
| TARGET RANGE 3800 M   TARGET UP 40 M |
| LAST SHOT  SHORT 200 M               |
+--------------------------------------+
                                        
                        ##              
                  o  ###### o           
   ####        ########[=#######o       
 ##########  ##########################
########################################
########################################
```

- Overlay: 38x14 box at rows 4-17, columns 1-38 on VIC; on VDC it is centred at columns 20-59. It hides the sky only while aiming and closes on FIRE so the shot and old trails are visible in flight.
- Rows fill in while computing: unfinished rows show `....` and the status says `COMPUTING...`, then `READY`. FIRE is allowed at any time.
- `>` `<` mark the ELEV row whose RANGE is nearest the target. The player still picks and interpolates the angle (that is the game).
- First shot of a round: LAST SHOT reads `NO SHOTS YET`. Then `LONG n M` / `SHORT n M` (to the nearest 10 M); direct hit reads `DIRECT HIT`.
- TARGET UP/DOWN n M is the height difference (`TARGET DOWN 25 M`). Table is recomputed on every charge change and each turn (wind drifts by up to 2 M/S per turn).
- Turns 1-2 of a match add a help row 16: `UP/DOWN ANGLE  LEFT/RIGHT CHARGE  FIRE`.

## 5. WAITING screen (VDC, Green waits; Tan is aiming)

```
GREEN ARMY  ROUND 3 OF 7  WINS 1 TO 1  SHOT 4/10   MODE LAND-LAND      HOLD FIRE
ANGLE 52  CHARGE 71   ENEMY AIMING: ANGLE 38  CHARGE 62   WIND << 07 M/S   21 C
================================================================================
                                                                                
                                                                                
                    TAN ARMY IS AIMING. HOLD FIRE!                              
                    YOUR TURN IS NEXT.                                          
                                                                                
        .   .                                                                   
      .                                                                         
    .                                                                           
   .                                                                            
 .                                                                              
                                  ##                                            
        ###                     ######                                         
      #######                 ##########            o                          
   o  ########               ############         ##########                    
[=#########################################################################     
################################################################################
```

Rows 16-24 repeat terrain (cut here). The waiting gun and men stay animated. Green's last trajectory (`.`, green) stays until Green fires again. VIC border = army colour on the active screen, black on the waiting one [Verify]. VDC border equals its background.

## 6. FLIGHT and IMPACT

Flight (VDC, Green fired, shell rises past the top; `^` on the separator row; VIC picks it up next):
```
GREEN ARMY  ROUND 3 OF 7  WINS 1 TO 1  SHOT 4/10   MODE LAND-LAND
ANGLE 52  CHARGE 71   WIND << 07 M/S   TEMP 21 C   ALTITUDE 420 M
=====================================^======================================
                                .    
                            .        
                        .            
                   .                 
             .                       
          .                          
   o  o [=##                         
```
- Shell: bright 2x2 quadrant glyph, trail in the firing side's colour. Crossing the bezel: shell leaves the right edge of the VDC at the same height it enters the VIC's left edge, one frame apart.
- Descending shell: whistle starts. Camera never moves.
- Impact (VIC): `X` flash 0.5 S, crater on land (hole in `#`), splash plume `^` on water. Message row 5 on both screens for 2 S: `DIRECT HIT!` / `SHORT 200 M` / `LONG 150 M` / `SPLASH! SHORT 300 M` (rounded to 10 M).
(`>` = men running away from the blast)
```
                  X                     
               X XXX o>                 
   ###        ##XXXX###  o>            
 ##########  ###########################
```

## 7. TITLE, JOIN

TITLE (VIC 40x25; VDC shows the large name and the how-to):
```
                                        
                                        
           F I R I N G   T A B L E      
        AN ENIAC ARTILLERY DUEL         
                                        
     GREEN ARMY: LEFT SCREEN, PORT 1    
     TAN ARMY:   RIGHT SCREEN, PORT 2   
                                        
        PRESS FIRE TO PLAY              
                                        
   UP/DOWN = RAISE / LOWER THE BARREL   
   LEFT/RIGHT = LESS / MORE CHARGE      
   FIRE = SHOOT                         
   READ THE TABLE, PICK YOUR ANGLE!     
```
VDC title: the same name centred in 80 columns, `GREEN ARMY: YOU ARE HERE (PORT 1)`, and a looping demo shell. 

JOIN (both screens; the starter's side says `PLAYER 1 READY`):
```
        TAN ARMY:  PRESS FIRE TO JOIN   
              3                         
     OR THE COMPUTER WILL PLAY TAN      
```
Count 3, 2, 1 with a tick each. On 0: `COMPUTER PLAYS TAN` or `2 PLAYERS!`. ROUND INTRO (3 S) shows `ROUND 1`, the mode (`LAND TO LAND`, `SEA TO SEA`, `LAND TO SEA`, `SEA TO LAND`), `WIND << 07 M/S  21 C  ALTITUDE 420 M`, and `WHO FIRES FIRST: GREEN ARMY`.

## 8. ROUND OVER, CEASE FIRE, MATCH OVER

Round over (winner screen / loser screen, centre rows 8-12):
```
         ROUND WON!                          YOUR GUN WAS HIT!
      TAN ARMY SCORES                        ROUND GOES TO TAN
   TAN 2   GREEN 1                            WAVE THE WHITE FLAG
```
Winner's men cheer, loser's men wave the white flag, both for 4 S.

CEASE FIRE (draw, both screens identical, centre):
```
           CEASE FIRE!
   10 SHOTS EACH. NOBODY WAS HIT.
        THE ROUND IS A DRAW.
```
Match over (first to 3, or after 7 rounds the higher score; equal = draw). 12 S, then title:
```
       GREEN ARMY WINS THE MATCH!       (OR: TAN ARMY ... / THE MATCH IS A DRAW!)
              FINAL  3 TO 1
        PRESS FIRE TO PLAY AGAIN
```

## 9. History card (attract, between matches, 14 S, both screens, hedged facts only)

VDC (80 cols):
```
        ENIAC: THE COMPUTER THAT MADE FIRING TABLES
        BUILT AT THE UNIVERSITY OF PENNSYLVANIA FOR THE U.S. ARMY.
        THE ARMY'S BALLISTIC RESEARCH LABORATORY NEEDED FIRING TABLES:
        BOOKS SHOWING HOW FAR A SHELL GOES FOR EACH GUN ANGLE.
        SHOWN TO THE PUBLIC IN 1946. ABOUT 18,000 VACUUM TUBES.
```
VIC (40 cols):
```
HUMAN "COMPUTERS" DID THE SUMS BY HAND.
ENIAC DID THEM MUCH FASTER (REPORTED:
SECONDS, NOT HOURS, PER TRAJECTORY).
SIX WOMEN WERE ITS FIRST PROGRAMMERS.
THIS GAME USES SIMPLER AIR DRAG THAN
THE REAL TABLES. PRESS FIRE TO PLAY!
```
Do not add figures beyond these. If unsure of a number, say "ABOUT" or leave it out. Docent should check the card against the museum's ENIAC exhibit text [Verify].

## 10. Controls

| Input | Action | Detail |
|---|---|---|
| Up / Down | ELEVATION 0-90 | Tap = 1 degree. Hold: after 0.4 S, 8 per S; after 1.5 S, 30 per S. Stops at 0 and 90. |
| Left / Right | CHARGE 20-99 | Left = less, right = more. Same hold-to-accelerate. |
| FIRE | Shoot | Only on your turn, after release since turn start. |
| Other side's stick | Ignored | No beep, no effect. |
| RUN/STOP, RESTORE | Do nothing | |
| CTRL + C= + F1 | Restart to title | Held 1/2 S. Docent only. |
| CTRL + C= + F7 | Full reset (scores, attract) | Held 1/2 S. Docent only. |

Chord is read from the keyboard matrix; a joystick on port 1 cannot fake it. Nothing about docent keys appears on screen.

## 11. Colour plan [Proposal, Verify on both monitors]

| Item | VIC (palette no.) | VDC RGBI (no.) |
|---|---|---|
| Sky (background) | BLUE (6) | DARK BLUE (2) |
| Terrain | MEDIUM GRAY (12) | LIGHT GRAY (14) |
| Water | CYAN (3) | DARK CYAN (6) |
| Green Army: guns, men, trail, HUD name | LIGHT GREEN (13) | LIGHT GREEN (5) |
| Tan Army: guns, men, trail, HUD name | YELLOW (7) | DARK YELLOW (12), LIGHT YELLOW (13) for HUD text |
| Shell and off-top marker | WHITE (1), always on top | WHITE (15) |
| Explosion | ORANGE (8), flicker YELLOW (7) | LIGHT RED (9), flicker LIGHT YELLOW (13) |
| Splash | WHITE (1) | LIGHT CYAN (7) |
| Crater | background colour over terrain | same |
| Overlay | text WHITE on BLACK box | WHITE on BLACK (box cells use black cell background via inverse) |

Waiting screen text is LIGHT GRAY so the live screen is brighter. Never rely on colour only: TAN/GREEN names and the HOLD FIRE text carry meaning.

## 12. Army men (1 cell, 2-frame glyphs; 2 to 3 per army, never harmed)

| Event | Behaviour |
|---|---|
| Idle | Walk back and forth within 6 cells of own gun, change direction at random. |
| Own gun fires | Men within 5 cells stop, hands on ears (glyph) for 1 S. |
| Impact within 6 cells | Run away from the impact column for 1.5 S, then resume. Stay on the field. |
| Round won | Both arms up, jump every 8 frames. |
| Round lost | One man waves a white flag, others kneel. |
| CEASE FIRE | Shrug (arms out), sit. |
| Attract/title | Walk across, no reaction to joystick. |

## 13. Sound (SID) [Proposal]

| Cue | Sound |
|---|---|
| Gun boom | Low noise burst + falling pitch, 0.4 S |
| Elevation / charge tick | Soft click every 5 degrees or 5 charge (not on every step) |
| Table row fills | Tiny blip per row; silent when row already known |
| Falling-shell whistle | Descending triangle tone while shell descends |
| Explosion | Noise with long decay, 0.8 S |
| Splash | Short high noise, 0.3 S |
| Join tick | One beep per second; higher beep at 0 |
| Round win fanfare | Original 4-note rising phrase, 1.5 S |
| CEASE FIRE | Low double tone |
| Match over | Longer original fanfare, 4 S; draw = two flat notes |

## 14. Wording rules
- Use plain words: ANGLE for kids (ELEV in the table, since it is the real column name), CHARGE for powder, RANGE for distance. Always show units in the header (M, S).
- Say what to do: "PRESS FIRE", "HOLD FIRE", "READ THE TABLE". No "ERROR", no jargon, no insults. A miss is "SHORT 200 M", not "FAILED".
- No demo data on failure: if the table cannot compute, show `TABLE NOT READY`.
- 40-column limit applies to every VIC line and to the overlay on both screens.
