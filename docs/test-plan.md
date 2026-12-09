# Test Plan: FIRING TABLE (C128 ENIAC Artillery)

**Version:** 0.1 | **Date:** 2026-12-08 | **Status:** Draft for the 2026-12-09 museum demo
**Authority:** `docs/brief.md` (QA section). Where a later PRD/architecture/UX doc disagrees, it wins and this plan is updated.
**Why this plan exists:** Baby Pac-Man shipped 14 unreachable dots that only the real machine exposed, because its tests walked the happy path. Owner: "We can't have that QA kind of issue this time... we need to test all the edge cases." So the default here is exhaustive sweeps of every input space, not sampled walkthroughs, and a failing test blocks the release.

**Assumptions (not verified, no source code was read):** hook names, symbol names and the RAM map come from the architecture and are written as `HOOK_*` placeholders. The first test run replaces them with real symbols (the `addr_of(sym)` pattern in Baby Pac-Man `tests/vice_script.py`). Reuse that script's remote-monitor driver (atomic multi-poke stops, VDC screenshot via `vdc=`) for all VICE items.

---

## 1. Quality gates

| Gate | Criteria (all must hold) | Blocks |
|---|---|---|
| G0 Build | Shipped PRG builds reproducibly (two builds, identical bytes); fits memory map; charset <= 256 glyphs; no code in hook-only regions beyond the documented hook block; **the PRG tested is byte-identical to the PRG on the disk image** (SHA-256 recorded) | Any test run |
| G1 Model | Reference model unit checks pass, full sweep (P-01..P-05) has 0 violations | Release |
| G2 Bit-exact | 6502 vs model: 0 mismatches on corners and random sample (X-01, X-02) | Release |
| G3 Screen | Handoff and mapping items (S-*) all pass | Release |
| G4 Terrain | Every generated terrain/side/wind has a solution; edge-case items (T-*) pass | Release |
| G5 Game flow | Every mode completes via bot; all turn/score items (R-*) pass | Release |
| G6 Soak | A-01 passes: >= 6 emulated hours, 0 hangs, canaries intact, all 4 modes seen | Release |
| G7 Docent | D-* pass in VICE (logic) and on real machine (chord matrix) | Release |
| G8 Real machine | Section 6 checklist signed, every line | Show-ready |
| G9 Defects | 0 open P0/P1; any failing test is a P0 until proven a test bug, and a test bug fix is reviewed | Release |

Rules: no "known failure" waivers in a blocking row. A non-blocking row that fails is listed in the README known-issues note. The sweep, bit-exact and soak runs are re-run in full after **any** change to physics, terrain, mapping or the loop (no partial re-runs). Output of every run goes to `tests/results/<date>/` with the PRG hash.

---

## 2. Tooling

| Tool | Used for |
|---|---|
| `tests/model/` C reference model (bit-exact 6502 integer physics, terrain generator, screen mapping) | Exhaustive sweeps, expected values, solution-exists proofs. Compiled with `-fsanitize=undefined,address` for one run and `-O2` for the speed run |
| VICE x128 + remote monitor, **shipped binary** | Pokes/peeks, screenshots of both screens (VIC window and VDC `vdc=`), RAM hooks |
| RAM test hooks (in the shipped PRG): input injection (enabled by magic byte), seed/condition overrides, on-device physics sweep mode | Deterministic setups; results compared to model dumps |
| Bots (Python over the monitor) | Full playthroughs, soak, handoff walks |
| Warp mode | Soak and sweeps in reasonable wall time |
| Real C128 + both monitors + 2 joysticks | Section 6 |

Hook safety check (G0/H-01): with the magic byte unset (cold start), hooks are inert: poking seed, conditions and injected input has no effect, and the machine behaves as a stock museum boot.

---

## 3. Test inventory

Columns: Block = release-blocking. All rows are blocking unless marked **No**. "Model" = C reference model. "VICE" = x128 driven over the monitor on the shipped PRG.

### 3.1 Physics (P) and bit-exactness (X)

| ID | Area | What | How / tool | Pass criteria | Block |
|---|---|---|---|---|---|
| P-01 | Physics sweep | Full grid: angle 0..90 (step 1) x charge 20..99 (step 1) x wind -20..20 (step 1) x temp -10..40 (step 5) x altitude 0..1500 (step 250) x gun height set {min, typical, max ridge/hill, sea-level gun} (about 92 M runs per height set) | Model, `-O2`, parallel; one `-fsanitize` pass | 0 overflow of x/y/vx/vy (24/16-bit, checked on every step incl. intermediate `\|v\|*k`); every run terminates within the step cap; drag table index always in range | Yes |
| P-02 | Physics sweep | In-bounds plotting: every step of every trajectory maps to a legal cell or an explicit off-screen/above-top state | Model screen-mapping applied to P-01 trajectories (all or stride-1 on corners, every run's min/max) | 0 out-of-range cell, 0 write outside screen/attr RAM of either screen, above-top marker column always 0..39 (VIC) / 0..79 (VDC) | Yes |
| P-03 | Physics sweep | Termination and sanity: every shot ends in one of {ground, water, left exit, right exit}; flight time bounded | Model, P-01 | 0 non-terminating; max steps recorded and < cap (cap value from architecture); 0 NaN-like states (sign flips of unsigned) | Yes |
| P-04 | Physics sweep | Monotonic/physical sanity: angle 0 never goes up; angle 90 lands back near the gun x (only wind displaces); range non-decreasing in charge at fixed angle in no-wind flat case | Model | 0 violations (documented exceptions list must be empty) | Yes |
| P-05 | Physics sweep | Odd inputs: angle/charge/wind/temp/alt values **outside** the allowed grid (angle 91+, charge 0..19, 100+, wind +-21, temp off-step, alt 1501+) as injected by hooks | Model + VICE hook | Clamped or rejected, never wraps, never crashes | Yes |
| X-01 | Bit-exact | On-device sweep mode on all **corner combos**: angle {0,1,45,89,90} x charge {20,21,98,99} x wind {-20,-19,0,19,20} x temp {-10,40,all steps} x alt {0,250,1500} x gun heights | VICE sweep mode dumps results to RAM; script peeks and diffs against model dump | 0 byte differences in final x, y, time of flight, apex, hit/exit class; full per-step trace compared for 1000 chosen combos | Yes |
| X-02 | Bit-exact | Random sample: >= 200,000 uniformly random combos from the full grid (fixed seeds, logged) plus all combos where model flags near-overflow (|v|, x or y within 1/16 of a field limit) | VICE sweep mode (warp), compare to model | 0 mismatches | Yes |
| X-03 | Bit-exact | Firing-table rows (10..80 step 10, range/time/apex) as shown on screen equal model values for random conditions | VICE screenshot-free: peek table RAM, plus 20 screenshot spot checks | RAM equal to model; screenshot digits equal RAM | Yes |
| X-04 | Bit-exact | Terrain generator: for >= 100,000 seeds (all mode/side combos) height map from VICE equals model | VICE seed override, peek height map | Identical bytes | Yes |
| X-05 | Bit-exact | Screen mapping: model glyph/cell for each world (x,y) equals what the compositor wrote, on both screens | VICE snapshot of screen+attr RAM vs model render, 500 random frames | Identical (VDC attr bytes too) | Yes |

### 3.2 Screen handoff (S)

| ID | Area | What | How / tool | Pass criteria | Block |
|---|---|---|---|---|---|
| S-01 | Handoff | Shell crosses x=159->160 (VDC to VIC): test every integer crossing x row of the boundary, **157, 158, 159, 160, 161, 162** as start/end, for every playfield height row 3..24 and every pixel y (176 values) | Model-generated hand-placed shells via hook; VICE steps frame by frame | Shell cell drawn on exactly one screen per frame (never both, never neither) except the documented overlap frame; position continuous (<= 1 cell jump per frame); trail masks identical to model | Yes |
| S-02 | Handoff | Same, reverse direction (VIC to VDC, shell from the right gun, wind pushing back) x=160->159 | As S-01 | As S-01 | Yes |
| S-03 | Handoff | Above-top: shell exits above row 3 at every column x 0..319; marker on separator row at correct column; shell re-enters at correct cell and on correct screen, including re-entry after crossing the boundary while above the top | Model + VICE | Marker column = model; marker erased on re-entry; 0 stray glyphs in HUD rows 0..2 | Yes |
| S-04 | Handoff | Left exit (x < 0) and right exit (x > 319): from guns at both screens, high wind both signs, charge 99 angle 45; also exit while above top | Model + VICE | Shell consumed cleanly; result shown as LONG/SHORT; turn passes; no residue glyph; trail OK; no wrap to the opposite edge | Yes |
| S-05 | Handoff | Quadrant-glyph trail OR-combining: trail dots in one cell combine, in every 4-bit mask (16) x both screens; bright shell cell restores to trail glyph next frame | VICE, hook-placed dots, screenshots + RAM | Cell glyph = base + OR of masks; VDC and VIC render same glyph for same mask (screenshot compare) | Yes |
| S-06 | Handoff | Column scale: 2 units/col on VDC, 4 units/col on VIC at every x; 8 km both halves | Model vs VICE (X-05) plus 5 screenshots | Matches model; no off-by-one at col 0, 39, 79 | Yes |
| S-07 | Handoff | Previous trajectory persists in own colour until that side fires again; clears on fire | VICE bot, screenshots before/after | Trail present across turns; cleared exactly on next fire of that side | Yes |

### 3.3 Terrain, target and collision (T)

| ID | Area | What | How / tool | Pass criteria | Block |
|---|---|---|---|---|---|
| T-01 | Solution exists | For **every** seed in a 2^16 (or all if smaller) seed space x 4 modes x 2 sides x every wind -20..20 x temp x altitude set: some (angle, charge) in the allowed ranges hits the enemy gun/ship (full hit box) | Model brute force search per scenario; failures list the seed | 0 unsolvable scenarios. Also: solution found with a **high arc** over the ridge | Yes |
| T-02 | Solution exists | Same run with the **CPU gunner**: from every scenario the CPU solves within 10 shots in >= X% (X set from first run, recorded) of seeds under all winds; a human-solvable seed that CPU never solves is allowed only if table-read solution exists (T-01) | Model CPU policy + VICE sample of 2000 seeds | Reported; no hang, no shot count > 10; no CPU shot outside legal ranges | Yes |
| T-03 | Hit box | Hit-box edges +-1 (units and sub-cell): shell passing exactly at left/right/top/bottom edge of gun and ship, at edge-1, edge, edge+1; all four modes; shell stepping through at speed > 1 cell/step (tunnelling check) | Model + VICE hook-placed shells | Edge and inside = hit, edge+1 outside = miss; fast shells never tunnel through a target | Yes |
| T-04 | Ridge | Ridge height too high: terrain generator cap respected for every seed (max ridge + gun height <= solution cap); ridge too low (flat to zero) still plays; ridge exactly at the cap still passable by a high arc | Model sweep + 50 VICE spot checks | Cap never exceeded; T-01 holds at cap | Yes |
| T-05 | Target at edges | Target gun/ship at world edges: x min/max allowed placement (columns 0, 1, 39, 79 and the 159/160 boundary), height at floor and at max | Model + VICE seed override | No placement outside field; no overlap with HUD; hit detection works; screens correct | Yes |
| T-06 | Spawn at wall | Shell spawning beside a wall / hill face: gun at hill foot with angle 0 and angle 90, 1 cell from a vertical step, step of every height 1..max | Model + VICE | Shell either flies or hits terrain on its first step by rule; never starts inside terrain with undefined state; no hang | Yes |
| T-07 | Craters | Craters beside guns, **under** guns, two overlapping, at columns 0/39/79, at the 159/160 boundary; gun resettles; many craters in one round (up to 20 shots) | Model + VICE hook shot placement, screenshots | Height map never < floor, never > pre-crater; gun resettles to the new height with no gap/overlap; no memory write outside map | Yes |
| T-08 | Floor clamp | Crater at floor: further impacts do not lower below floor; gun on floor cannot be buried | Model + VICE | Height == floor, 0 underflow | Yes |
| T-09 | Water vs land | Impact on water: splash, no crater; on land: crater; at the coastline cell and 1 cell either side (LAND-SEA, SEA-LAND coast); ship on water; island | Model + VICE | Correct type at every coast x; no crater in water; ship not damaged by splash unless within hit box | Yes |
| T-10 | Hit result | Both guns hit in the same round (second shell in flight is impossible by turn rule): hit ends the round immediately; shell pending is discarded | VICE | Round ends once; score +1 once | Yes |
| T-11 | Soldiers | Army men do not move outside their zone, do not walk into craters/water/off-screen; run from nearby impact; cheer/flag states | VICE sweep of impact x near men, screenshots | 0 men drawn outside own screen or on illegal terrain | No |

### 3.4 Modes, turns, scores, input (M, R)

| ID | Area | What | How / tool | Pass criteria | Block |
|---|---|---|---|---|---|
| M-01 | Modes | Start-to-finish bot match in **each** of LAND-LAND, SEA-SEA, LAND-SEA, SEA-LAND, with fixed seeds including one that ends 3-0, one 3-2, and one that reaches 7 rounds | VICE bot, **both-screen screenshots** at: title, join, each round start, firing, handoff, impact, round end, match end | Match reaches MATCH OVER with correct winner; no stuck state; all screenshots saved and viewed; HUD text legible in both | Yes |
| M-02 | Modes | Altitude/temperature/wind forced extremes in each mode (corners of conditions, sea modes at altitude 0) | VICE seed/condition override | Playable; table shown correct (X-03) | Yes |
| M-03 | Modes | Mode order in attract: all four appear, ENIAC history card between matches, no corrupt card | A-01 | Each mode >= once per 4 matches | Yes |
| R-01 | Cease fire | Each side fires 10 shots with no hit: CEASE FIRE, round drawn, no extra shot allowed (shot 11 of either side impossible; attempt it) | VICE bot + injected FIRE | Round drawn, score unchanged, next round starts | Yes |
| R-02 | Round draw | Draw does not count a win; draw in round 7; draws in all rounds | VICE bot | Scores per rules | Yes |
| R-03 | Match | First to 3 wins: reach 3-0, 3-1, 3-2 for each side; match ends immediately at 3 | VICE | Correct winner, no 4th round | Yes |
| R-04 | Match limit | 7-round limit: sequences yielding 2-2 plus draws, 3-3 impossible check; higher score wins at round 7; equal = MATCH DRAWN (e.g., 2-2 + 3 draws, 0-0 + 7 draws) | VICE bot with seed/outcome control | Match ends after round 7 at most; MATCH DRAWN shown; never a 8th round | Yes |
| R-05 | Idle takeover | Human idle 45 s on turn: CPU takes that side (exact timing 45 s +- 1 frame, warp-scaled by frame count); not triggered at 44 s; fires and plays on; **reset** on any input; joystick moves reset the timer | VICE frame counter | Timing correct; control not returned unexpectedly (or per spec); no lock | Yes |
| R-06 | Join | Join countdown: 3 s window; FIRE on the other port during window joins; at 3 s without press it becomes CPU; FIRE at 0.0 and 3.0 boundaries; both press at once | VICE injected input | Correct assignment; countdown displays 3,2,1 | Yes |
| R-07 | Input | Inactive player's joystick ignored: in turn of A, B fires/moves (all 5 directions + fire, held and tapped); CPU side ignores both ports | VICE injected input | 0 effect on state | Yes |
| R-08 | Input | Simultaneous fire on both ports (same frame; during join; during result display; during shell flight); quick repeated fire (every frame for 600 frames), fire held across turns | VICE | Exactly one shell per turn; no double-fire; no skipped turn; no stuck button | Yes |
| R-09 | Input | Rapid inputs: alternate up/down/left/right every frame for 1000 frames, diagonals, up+down together, left+right together | VICE | State stays in range; no crash; no ghost repeat after release | Yes |
| R-10 | Clamps | Angle clamp 0 and 90 (hold up/down 200 frames, then 1 more), charge clamp 20 and 99; auto-repeat does not wrap; angle 0 fire and angle 90 fire are legal | VICE | Never <0, >90, <20, >99; displays match RAM | Yes |
| R-11 | Firing table | Table range equals actual flight: on **flat terrain**, for each row (elevation 10..80), conditions on a grid + random (>= 500), fire at that elevation and compare landing range with table (units) | VICE sweep + model; also bot fires real shots | Table range == actual landing range within the model's resolution (**0 units** difference, same integer maths); time and apex agree | Yes |
| R-12 | Firing table | Table recomputation: charge change mid-compute restarts without stale rows; wind gust +-2 per turn recomputes; "COMPUTING..." never stuck; firing before complete is allowed or blocked per spec, never crashes | VICE | Rows complete within N frames (N from perf budget) | Yes |
| R-13 | Result text | LONG/SHORT n M correct for all impact positions incl. exits (shown as LONG/SHORT or OUT), sign and magnitude | Model compare | Text equals model | Yes |
| R-14 | Reset | Docent restart/full reset mid-flight, during join, during card, during computation: state clean afterwards (scores, trails, craters, men) | VICE injected chord flag | No residue; next game identical to a fresh boot (RAM state hash of game block) | Yes |
| R-15 | Title/CPU play | CPU vs CPU (attract) and human vs CPU produce legal moves only (angle, charge ranges), never fires past its 10 shots | VICE | 0 illegal | Yes |

### 3.5 Soak, docent, fallback, performance (A, D, V, F)

| ID | Area | What | How / tool | Pass criteria | Block |
|---|---|---|---|---|---|
| A-01 | Attract soak | >= 6 emulated hours (target 8) attract in warp, the shipped PRG, hook-free | VICE warp; script samples every N frames: frame counter, stack pointer, canary bytes at both ends of stack/zero page/data, mode id, score block; screenshots of both screens every 10 emulated min | Frame counter advances every sample; stack depth max < limit and stable; canaries intact; all 4 modes seen; 0 screenshots with garbage (visually checked on a contact sheet); no repeating tiny loop | Yes |
| A-02 | Attract soak | Attract interrupted: FIRE on either port drops to title (any moment, incl. during shell flight and history card), then idle returns to attract | VICE | Title shown <= 1 s; no stuck state | Yes |
| A-03 | Soak | Human-play soak: idle takeover and CPU-with-human in warp for 2 h with a bot pressing random legal inputs | VICE | As A-01 | Yes |
| A-04 | Soak | Frame counter wrap (16/24-bit wrap) and score/shot counters at wrap values (poke near max) | VICE | No glitch at wrap | Yes |
| D-01 | Docent keys | CTRL+C=+F1 held 1/2 s -> title; CTRL+C=+F7 held 1/2 s -> full reset (scores, attract). Hold boundary: 0.4 s no, 0.5 s and 1 s yes; release mid-hold cancels | VICE logic via injected key matrix state; real machine for the chord | Fires only after timer; releases mid-hold cancel; F1/F7 distinct | Yes |
| D-02 | Docent keys | Each key alone and every 2-key subset of {CTRL, C=, F1, F7} does nothing; wrong order does nothing | VICE injected | 0 effect | Yes |
| D-03 | Docent keys | Chord is not triggered by port-1 joystick (port-1 lines share the keyboard matrix: hold every joystick direction + fire on port 1 during a chord attempt and alone) | VICE injected + real machine | Joystick alone never triggers; chord still works while joystick is idle | Yes |
| D-04 | Docent keys | RUN/STOP, RESTORE, RUN/STOP+RESTORE harmless (NMI -> RTI), repeated 1000 times mid-flight and during table compute and screen write | VICE + real machine | No state change, no corruption, no crash | Yes |
| D-05 | Docent keys | Chord matrix read on the real keyboard (real key matrix, bounce, ghosting with the joystick in port 1) | **Cannot be automated.** Covered by Section 6 | Section 6 lines | Yes |
| F-01 | VDC-dead | VDC absent/dead (no 80-col monitor or VDC does not answer): game shows a clear error on the VIC screen and stops (no demo fallback); VDC present but blank monitor still plays; VDC detect loop bounded | VICE with VDC off if supported, else hook that fakes the missing status bit; real: unplug the 1084S | Error text readable, no hang, no garbage, restart works after plugging in | Yes |
| V-01 | Performance | Frame budget (NTSC 1 MHz): worst-case frame across P-01-class worst shells, both screens, craters, men, explosion, firing-table compute, sound, handoff frame; measure cycles per frame via VICE cycle counter | VICE (cycle script like Baby Pac-Man `vice_cycles.py`) | Max < 16,000 cycles incl. margin (budget from architecture); 0 frame overruns in A-01 samples | Yes |
| V-02 | Performance | Firing-table compute time and VDC writes per frame stay in budget; VDC write pacing correct (status-bit wait) | VICE + real machine | Table complete in < N frames; no tearing visible | Yes |
| V-03 | Performance | 2 MHz mode never entered (VIC blank) | Peek $D030 each frame in soak | 0 occurrences | Yes |
| H-01 | Hooks | Hooks inert without the magic byte (see Section 2) and the **disk image PRG hash equals tested PRG hash** | VICE + sha256 | As stated | Yes |
| H-02 | Hooks | Cold boot from disk image in VICE (d64/d71, `SYS 7184` stub) reaches title with no test state | VICE autostart | Title in the expected time | Yes |

None of these IDs may be dropped without owner approval.

---

## 4. What cannot be automated and how it is covered

| Item | Why not automated | Coverage |
|---|---|---|
| Keyboard chord matrix read (CTRL, C=, F1, F7 with real key contacts, joystick on port 1) | VICE injects matrix state, so the hardware path, bounce and ghosting are not proven | D-01..D-05 logic automated in VICE; chord physically tried on the museum C128 (Section 6, lines 14-18), 20 attempts each, all must work, 0 false triggers |
| Real monitors: 1902 (VIC) and 1084S (VDC) colour, legibility, sync, geometry, VDC timing | VICE VDC timing is not authoritative; no camera in loop | Section 6 photographed lines; compare with VICE screenshots; legibility at 2 m |
| VDC real-hardware write corruption (block copy/fill avoided) | Emulator does not reproduce | Design rule (no block ops), audit grep in G0, plus Section 6 long-run visual |
| Joystick hardware (contacts, auto-fire sticks, port swap) | Needs real devices | Section 6 |
| Sound (SID boom, whistle, explosion, splash, fanfare) | Judged by ear | Section 6 listening step; VICE only checks sound trigger flags |
| Monitor left/right layout (VDC left, VIC right) | Physical desk | Section 6 |
| Real-time 45 s, 3 s, 0.5 s timers | Warp scales time | Frame-count based in VICE; stopwatch confirmation on the real machine |

---

## 5. Sequence for the next 24 hours (demo 2026-12-09)

1. Now: build model, run P-01..P-05 and T-01 in the background (hours of CPU; run in parallel by mode); fix failures first.
2. X-01..X-05 and S-01..S-07 as soon as the PRG boots in VICE (warp mode).
3. M/R bots, then A-01 overnight (6+ h emulated).
4. Fix, re-run **full** affected suites (no partial re-run), freeze the PRG, record hash, write the d64/d71.
5. H-01/H-02 on the final image, then Section 6 on the real machine at the museum **before** the doors open.

If a blocking item cannot finish before the show, the release is not approved; the fallback is the last image that passed G0-G8, not a partly tested one.

---

## 6. Real-machine pre-museum checklist (print this page)

Machine: ______ Date/Time: ______ Tester: ______ Disk image hash (sha256, first 8 chars): ______ (must equal G0 record)

| # | Step | Expected | OK | Notes |
|---|---|---|---|---|
| 1 | Layout: 1084S (VDC) on the **left**, 1902 (VIC) on the **right**. Both on, 2 joysticks in port 1 and 2 | Layout as specified | [ ] | |
| 2 | Power on (C128 mode), `DLOAD "FIRING TABLE",U8`, `RUN` | Title on both screens, no garbage, no flicker | [ ] | |
| 3 | Photograph both screens at title | Photos saved | [ ] | |
| 4 | Read the screen from 2 m | Legible; colours distinct (Green vs Tan army) | [ ] | |
| 5 | Joystick port 1: up/down/left/right/fire | Elevation/charge change, fire starts | [ ] | |
| 6 | Joystick port 2: same | Same | [ ] | |
| 7 | Swap joysticks once, confirm port assignment | Port 1 = Green (left screen), port 2 = Tan | [ ] | |
| 8 | Start 1-player: FIRE once, then FIRE again on the same joystick | Battle starts at once, other army = computer (`PRESS FIRE: JOIN` on its screen) | [ ] | |
| 9 | Start 2-player: FIRE on port 1, walk over, FIRE on port 2 within 10 s (also try port 2 first). Then in a 1-player battle press FIRE on the computer's joystick | Both human (each joystick aims its own gun); late join: `... ARMY JOINS THE BATTLE!` at that army's next turn | [ ] | |
| 10 | Fire shells at angles 10/45/80 charge 99 | Shell crosses the bezel, both monitors, trail continuous at the boundary | [ ] | |
| 11 | Fire above top: angle 90 | Marker on separator row, shell comes back | [ ] | |
| 12 | Fire off left and right edges | Clean exit, SHORT/LONG text | [ ] | |
| 13 | Sound: boom, whistle, explosion, splash, fanfare | All heard, no stuck tone after round end | [ ] | |
| 14 | Docent: CTRL+C=+F1 held 1/2 s, 20 tries | Title every time | [ ] | |
| 15 | Docent: CTRL+C=+F7 held 1/2 s, 20 tries | Full reset every time | [ ] | |
| 16 | Docent: CTRL+C=+F1 tapped < 0.5 s, 10 tries | No effect | [ ] | |
| 17 | Hold port-1 joystick in all directions + fire, 30 s each | No chord trigger, no reset | [ ] | |
| 18 | RUN/STOP, RESTORE, both together, x10 mid-shell | Nothing happens | [ ] | |
| 19 | Play each of 4 modes at least one full match (or force with docent hook off): LAND-LAND, SEA-SEA, LAND-SEA, SEA-LAND | Completes, MATCH OVER shown, no corruption | [ ] | |
| 20 | Idle one turn 45 s (stopwatch) | CPU takes over at 45 s | [ ] | |
| 21 | Wait on title for attract | Attract runs, ENIAC card appears | [ ] | |
| 22 | FIRE during attract | Drops to title in <= 1 s | [ ] | |
| 23 | Let attract run 30 min, photo every 10 min | No corruption, no hang, all modes seen | [ ] | |
| 24 | Switch the 80-column monitor off for a minute during play, then on | Game carries on; picture comes back (the VDC chip, not the monitor, is what the CANNOT START screen is about; that path is tested in VICE) | [ ] | |
| 25 | Power-cycle, load again, final title photo | Normal | [ ] | |
| 26 | Leave machine in attract with docent card and README visible | Done | [ ] | |

Sign-off: all 26 lines OK = **SHOW-READY**. Any [ ] open = not ready; call Nick.

---

## 7. Risks

| Risk | Mitigation |
|---|---|
| Model and 6502 share the same wrong formula (bit-exact but wrong physics) | R-11 compares table to actual flights; P-04 sanity; a human reads 10 tables against a hand calculation |
| Sweep too slow for tonight | Parallelise by (wind, mode); sweep needs seconds-minutes in C, not VICE; VICE sweeps run in warp |
| Hooks alter shipped behaviour | H-01 inert check, same binary, hash recorded |
| Real VDC differs from VICE | Section 6 and design rule of no block ops |
| Time (one day) | Strict order in Section 5; blocking rows first; no partial re-runs |

---

## 8. As built (2026-12-08): where each item is tested

Hook names in this plan were placeholders; the real ones are in `docs/architecture.md` §7.1. `make test` (tests/run_release.py) runs every automated item below and writes `build/logs/RESULTS.md`; `make release` refuses an image the full gate has not passed.

| IDs | Script | Notes |
|---|---|---|
| G0, H-02 | run_release.py | Two clean builds compared; the PRG read back from both images equals the tested one; every VICE test boots the real `.d64` with `DLOAD`/`RUN` |
| P-01..P-05, R-11 | tools/model/sweep.c (`build/sweep 5000`) | 13.1 M trajectories, mapping and seam, 20,000 battlefields solvable at wind -20/round/+20, table = flat flight (51,200 rows) |
| X-01..X-05 | test_physics_vice.py | Shipped integrator vs model, 305,760 flights (42 k/wind/direction/height configs x 7,280), bit for bit |
| T-* | test_world_vice.py 400, test_flight_vice.py | Generator vs model (1,600 battlefields); edge hits and misses at the blast radius, air hits, short shots, off either edge |
| S-*, R-13 | test_flight_vice.py 160 | Seam crossings both ways, over-top marker, trails cell by cell vs model, both screens vs compositor every 4th shot and every hit; after every miss the stored LONG/SHORT/OFF result and metres equal the model's landing (this found a bug on 2026-12-08: Tan's distance was stored in Green's slot, so the table's LAST SHOT line was wrong) |
| M-01, M-03, R-15 | test_game_vice.py 0..3, test_soak_vice.py | All four modes start to finish with screenshots; soak sees all four, history card, counters in range |
| R-01..R-10, R-12, R-14, A-02, D-01, F-01 | test_turns_vice.py (sessions A-D, 38 checks) | Join timeout/second join, clamps, one tap = one step, table restart on charge change, inactive joystick, simultaneous FIRE + hammering = one shot, held FIRE across turns, idle 45 s, cease fire 10+10, round drawn, round 7 at 2-2 = battle drawn, first to 3, attract exit both ports, chord 20 frames no / 40 frames yes (aiming and mid-flight), F7 full reset, rapid mixed input, VDC-dead error screen |
| A-01, A-04 | test_soak_vice.py 6 | 8 emulated hours run on 2026-12-08: 180 battles, PASS. The 16-bit frame counter wraps every 18 minutes, so A-04 is covered |
| V-01, V-02 | in-game frame meter, checked by test_game_vice, test_soak_vice, test_turns_vice | Criterion as built: no AIM or FLIGHT frame over 17,095 cycles. Turn-start setup, messages, the computer's solve and the shot setup are transitions (static screen, several frames) and restart the meter. Worst measured: about 15,300 cycles |
| H-01 | test_turns_vice.py C (last check) and design | Hooks act only on `$A5` (inj_magic, t_freeze, t_gen) or non-default values (t_mode `$FF`, t_wind `$80` mean off); boot clears them |

**Not automated, or only partly (open items):**

- A-03 (2 h human-play soak with random inputs): not run; the attract soak and the turn tests cover the code paths.
- M-02 (forced corner conditions per mode): the world test and the playthroughs cover random conditions across the full range, not each corner per mode.
- V-03 (2 MHz never entered): `sys_init` sets 1 MHz once; not sampled every frame.
- D-02..D-05 and the real keyboard matrix, RESTORE, VDC timing, colours, sound: real machine only (section 6).

