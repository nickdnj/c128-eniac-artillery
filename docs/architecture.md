# Software Architecture: FIRING TABLE (C128 ENIAC Artillery)

**Version:** 0.1 | **Date:** 2026-12-08 | **Status:** Draft, design fixed for the 2026-12-09 show
**Source of truth:** `docs/brief.md`. This doc records how the brief maps onto code; where they differ, the brief wins until this doc is revised. File names below are indicative: the code wins on names.
**Base:** Baby Pac-Man (`../baby-pac-man-for-commodore-128`): toolchain, `src/lib`, `src/hw`, linker cfg, VICE remote-monitor harness.

## 1. Summary

One PRG, 6502 assembly (ca65/ld65), BASIC stub `10 SYS 7184`, code at `$1C10`. It runs at 1 MHz with ROMs banked out (`$FF00=$3E`), no interrupts (NMI/IRQ vectors point at an RTI) and a raster-polled 60 Hz frame loop. Both monitors run in text mode with **one shared custom charset**: VIC 40-col (right monitor) and VDC 80-col 16K (left monitor). One world strip of 320 units spans both screens. Every cell is built by one compositor from layers. A fixed-point integrator, with the same integer maths in three places (shell flight, background firing table, C reference model), drives the game and makes it testable bit-for-bit. The shipped PRG is the tested PRG: test hooks are RAM flags, not build variants.

| Decision | Choice | Why |
|---|---|---|
| Display | Text mode on both chips, 2×2 quadrant glyphs for shell/trail | One code path, cheap updates, trails combine by OR |
| VDC access | CPU writes via `$D600/$D601`, poll every access, **no block copy/fill** | Block ops corrupt on real hardware (Baby Pac-Man R1) |
| Timing | Raster poll on line 251, no IRQs | Proven in Baby Pac-Man; RESTORE/RUN-STOP harmless |
| Clock | 1 MHz only | 2 MHz blanks the VIC screen |
| Physics | 24-bit position / 16-bit velocity fixed point, linear drag | Bit-exact against a C model; no overflow by construction (swept) |
| Tests | Hooks in RAM, poked over the VICE monitor | No AUTOPLAY build: the tested binary is the shipped binary |

## 2. Modules

**Reused unchanged from Baby Pac-Man `src/lib` + `src/hw`:** `stub.s` (BASIC stub), `sys.s` (`sys_init`, `ram_vectors`, `wait_frame`, `detect_video`, CIA timer helpers, `vdc_basic_init`), `vdc.s` (`vdc_wait/wreg/rreg/setaddr/put/get`, bounded busy-poll with `vdc_dead`), `screen.s` (print, number formatting, row address tables), `macros.inc`, `c128.inc`, `scr.inc`, `src/linker/c128.cfg` (linked with `-D MAINTOP=0xC000`). The `vdc_fill` export is not called by the game.

**New in `src/game/`:**

| Module (as built) | Responsibility |
|---|---|
| `main.s` | Root unit (includes the rest). Boot, ROM glyph copy (kept below `$4000`), frame loop `frame_tick`, state machine (title, join, attract, match, round, turn, fire, impact, hit, cease, round/match over, history card), human and CPU aiming, boom/splash animation, test hooks, all texts |
| `world.s` | PRNG (xorshift16), `colof`, seeded terrain/gun/conditions generator `gen_round`, per-turn gust, density index `kfor` |
| `phys.s` | `phys_step`, `shell_init`, `collide`, background firing table (`table_start`, `table_tick`, 12 steps per frame) |
| `draw.s` | Glyph/charset setup on both chips, cell compositor `compose`/`draw_cell`, row and column redraws, layer helpers, trails |
| `objects.s` | Guns and barrels, ships, wrecks, army men (walk, cover ears, flee, cheer, white flag), explosion/splash fx, craters, shell drawing and off-top marker |
| `hud.s` | HUD rows on both screens, firing-table box and rows, messages |
| `input.s` | Joysticks, FIRE edges, hold-repeat, idle timer, docent chord, injection override |
| `sound.s` | SID effects and fanfare, ticked once per frame |
| `cpu.s` | CPU gunner: reads its own firing table, corrects from its last impact, aim error shrinks each shot |
| `tools/mkchars.py`, `tools/mktables.py` | Generate the shared charset and the SIN8/KTAB tables (the tables go to both the 6502 build and the C model) |

**`tools/model/`** (C, host): bit-exact reference of physics, firing table, terrain generator and PRNG (§7.3).

## 3. Memory map

### 3.1 C128 RAM bank 0 (runtime, `$FF00=$3E`)
| Range | Use |
|---|---|
| `$0002-$00FF` | Zero page: lib pointers (`sptr`, `num`, `tmp`, ...), physics registers, compositor pointers |
| `$0100-$01FF` | Stack |
| `$0200-$0FFF` | Game state: match/round/turn, both guns, conditions, PRNG, firing-table results, sound state, **test-hook block** (fixed address, also in the `.lbl` file) |
| `$1C01-$1C0F` | BASIC stub |
| `$1C10-$6FFF` | Code, RODATA, BSS (≈ `$1C10-$5EA6` today). Linker fails the build past `$7000` |
| `$7000-$A3FF` | Layer arrays, 128 bytes per row: Green trail `$7000`, Tan trail `$7D00`, object glyphs `$8A00`, object colours `$9700` |
| `$A400-$BFFF` | Sweep-hook buffer (test only) |
| `$C000-$C3E7` | VIC screen (bank 3) |
| `$C400-$C7FF` | Free |
| `$C800-$CFFF` | VIC charset (256 × 8) |
| `$D000-$DFFF` | I/O: VIC, SID, MMU, VDC `$D600`, colour RAM `$D800`, CIA1/2 |
| `$FF00-$FF04` | MMU (not RAM) |
| `$FFFA-$FFFF` | NMI/IRQ vectors → RTI |

VIC bank 3 is selected by CIA2 `$DD00` bits 1–0 = 00, with the VIC on RAM bank 0 (`$D506`). Bank 3 has no character-ROM shadow, so the custom charset at `$C800` is what is shown [Unconfirmed on real C128: check the title screen glyphs on the museum machine].

### 3.2 VDC RAM (16K)
| VDC address | Use |
|---|---|
| `$0000-$07CF` | Screen codes 80×25 |
| `$0800-$0FCF` | Attributes 80×25 (RGBI + flags) |
| `$1000-$1FFF` | Free |
| `$2000-$2FFF` | Charset, 256 glyphs × 16-byte stride (same glyphs as VIC) |
| `$3000-$3FFF` | Free (alternate charset unused) |

## 4. Physics (identical in game, firing table and model)

- As built: `x`, `y` signed 24-bit with 8-bit fraction; `vx`, `vy` signed 24-bit with 16-bit fraction. **1 step = 1 frame** in flight; the HUD shows time as steps × 0.2 s (game scale).
- Each step, in this order:
  1. `vx -= drag(vx - wind)`
  2. `vy -= g + drag(vy)`
  3. `x += vx`
  4. `y += vy`
- `drag(v) = sign(v) * ((|v| * k) >> 6)` on `v >> 8`, `k` = 32..53 from KTAB: shift the unsigned magnitude, then apply the sign (truncates toward zero). `k` comes from a table of air density by temperature and altitude, where altitude = battlefield altitude + gun height (sea modes: 0).
- `wind` is the round's wind (−20..+20 m/s, ±2 m/s gust per turn), converted to 8.8 units/step by a table. `g` and the initial-velocity scale (sine table × charge 20..99) are constants. **Constants and tables have one source**, and a test diffs the 6502 copy against the model.
- Linear drag is a stated simplification. ENIAC used measured drag functions, and the HUD/history card says so.
- Termination: below the height map at `x` (land: crater; water: splash), object hit-box hit, `x` outside 0..319, or a step cap. Every combination is proved to terminate by the sweep.
- Firing-table row: the step where `y` falls back through launch height → range = |Δx| × 25 m, time shown = steps × 0.2 s, apex shown × 10 m.

## 5. World → screen mapping

- **x (world units, 1 unit = 25 m, 0..319 = 8 km):** `x < 160` → VDC column `x >> 1` (2 units/col, 80 cols); `x ≥ 160` → VIC column `(x−160) >> 2` (4 units/col, 40 cols). Both monitors show the same width of ground. Quadrant column: VDC `x & 1`; VIC `((x−160) >> 1) & 1`.
- **y (pixels, 0 = bottom of row 24):** row = `24 − (y >> 3)`, quadrant row = `(y >> 2) & 1`. Playfield rows 3..24 (176 px); rows 0–2 are the HUD. `y ≥ 176`: not drawn; a marker shows the column on the HUD separator row.
- **Shell/trail glyph** = quadrant base + 4-bit mask. The trail layer ORs the two sides' nibbles. Each side's last trajectory stays in its own colour until it fires again. The shell cell is drawn bright on top.
- The screen handoff is just the `x = 159/160` boundary in the mapping. No special case exists, and §7 sweeps every crossing.

## 6. Frame loop, budget, state machine

**Budget:** NTSC ≈ **17,045 cycles/frame** (1.0227 MHz ÷ 60). Baby Pac-Man assumed 263 × 65 = 17,095 [Unconfirmed: measure with the CIA timer]. Plan against the lower figure.

| Phase (per frame) | Est. cycles |
|---|---|
| `wait_frame`, input + chord scan, hooks | ~500 |
| State update, objects/soldiers, CPU gunner | ~1,500 |
| Physics step (shell in flight) | ~400 |
| Compositor: VIC dirty cells (~60 each) + VDC dirty cells (~150–200 each: setaddr + char, setaddr + attr) | ≤ 8,000, queue capped per frame |
| HUD text, sound tick | ~1,500 |
| Firing-table steps (~300 each) until the raster cutoff line | remainder |

**As built:** each frame does its work, then `frame_tick` spends the time left on background work before waiting for line 251: the firing-table integrator (steps while the frame is under 13,824 cycles old; the next row's setup only under 12,288) and, after FIRE, restoring the playfield under the closed table (cells while under 12,288). The table box itself is drawn one row per frame and its rows in halves; a frame that moves the gun skips the table step. Measured in VICE with the in-game meter: worst AIM/FLIGHT frame about 15,300 cycles in every mode, none over budget. Before this, closing the table took 711,000 cycles (a 0.7 s pause at every shot) and holding RIGHT overran most frames. Full-screen redraws (round setup: ~4,000 VDC bytes) take several frames behind a static screen. That is acceptable.

```mermaid
stateDiagram-v2
    [*] --> BOOT
    BOOT --> ATTRACT
    ATTRACT --> TITLE: FIRE either port
    ATTRACT --> HISTORY: match over
    HISTORY --> ATTRACT: next mode
    TITLE --> JOIN: FIRE (that side human)
    JOIN --> ROUND_SETUP: 3 s (other side human or CPU)
    ROUND_SETUP --> AIM: terrain, conditions, draw
    AIM --> FLIGHT: FIRE (table computes in background)
    FLIGHT --> IMPACT
    IMPACT --> AIM: miss, shots left (other side)
    IMPACT --> ROUND_END: hit, or 10 shots each (CEASE FIRE)
    ROUND_END --> ROUND_SETUP: no winner yet
    ROUND_END --> MATCH_END: 3 wins or 7 rounds
    MATCH_END --> TITLE
```
Global transitions: docent CTRL+C=+F1 (½ s) → TITLE; CTRL+C=+F7 (½ s) → full reset (scores, ATTRACT). Idle 45 s in AIM → CPU takes that side. ATTRACT is CPU vs CPU across all four modes and must run for hours (frame counter wrap and PRNG are covered by the soak test).

## 7. Test what you ship

### 7.1 Hook bytes (as built; names are in `build/firing-table.lbl`, poked over the VICE remote monitor by `tests/ftvice.py`)
| Field | Meaning |
|---|---|
| `inj_magic` | `$A5` = injection on: `inj1`, `inj2` (port bits) and `inj_keys` (b0 CTRL+C=+F1, b1 CTRL+C=+F7) replace the hardware reads |
| `t_seed` (2), `t_mode`, `t_wind` | Seed, mode (`$FF` = normal) and wind (`$80` = normal) for the next round |
| `t_gen` | On the title: generate a round from `t_seed`/`t_mode` and write `t_k0`/`t_k1` (world test) |
| `t_sweep`, `sw_*` | Sweep mode: integrate a block of angle/charge pairs and write results to `$A400+` (physics test) |
| `t_freeze` | `$A5` holds the frame loop so the harness can read and poke a stable state |
| `t_held` | Read-only: `$A5` while the game is actually holding in its freeze loop (the harness waits for it; never a fixed sleep) |
| `t_stop` | b0: the game freezes itself at every turn start, b1: when a shell lands. Makes the tests deterministic however slow the host is |
| `t_vrow`, `vrbuf` | Read one VDC row back into RAM (screen checks) |
| `g_state`, `frame`, counters | Read-only: state, frame counter, `matches`, `rounds`, `shots_tot`, `hits_tot`, `draws_tot`, `mdraws`, `dk_count`, `sp_min`, `lostc`, `canary1`/`canary2`. Counters change before the state they belong to |
| `cyc_max`, `cyc_slow`, `cyc_where` | Frame meter (CIA1 timer A, always on): longest AIM/FLIGHT frame in cycles, frames over 17,095, and the call site of the longest one. Transitions (turn start, messages, the computer's solve, the shot setup) restart its clock |
| `vdc_dead` | Set by `lib/vdc.s` when the VDC stops answering; the game then shows FIRING TABLE CANNOT START on the VIC and stops (no one-screen fallback) |

### 7.2 Coverage hooks enable
Bit-exact integrator checks (corner combos + large random sample, model vs VICE), screen handoff at every crossing x/height, terrain/target edge cases via seed/condition override, scripted playthroughs of every mode with both-screen screenshots, turn/score/idle/cease-fire logic via injected input, attract soak, docent chords via `inj_keys`.

### 7.3 Reference model (`tools/model/`, C)
A bit-exact copy of the 6502 maths, using explicit 24/16-bit masking and the same shift/sign order. It also copies the firing table, the terrain generator and the PRNG. Host sweeps cover every angle 0–90 × charge 20–99 × wind −20..20 × temperature × altitude: no overflow, terminates, never plots out of bounds, and terrain always has a solution. Model output is the oracle for the VICE checks. Any mismatch fails the release.

## 8. Input and docent chord

- Port 2 = `$DC00`, port 1 = `$DC01`. Only the active gunner's port is read for aiming. FIRE on either port works on TITLE/JOIN/ATTRACT.
- Chord: write `$DC00=$7F`, read CTRL (row 2) and C= (row 5); write `$DC00=$FE`, read F1 (row 4) and F7 (row 3) [Unconfirmed matrix positions, as in Baby Pac-Man §9.5]. Port-1 joystick lines pull `$DC01` bits 0–4 low and can fake CTRL/F7/F1. **C= (bit 5) is not a joystick line**, so a joystick alone cannot complete the chord. The scan is also skipped on any frame where a port line is active. Held 30 frames (½ s), it fires once, then re-arms only after release.

## 9. Risks

| Risk | Mitigation |
|---|---|
| **VDC throughput** (busy-poll per byte, two address sets per cell) | Dirty-cell compositor with shadow compare, per-frame write cap and queue. Trails touch only new cells. Measure cycles with the CIA timer on the real machine [Unconfirmed on hardware] |
| **Chord vs port-1 joystick ghosting** | C= required (not a joystick line), skip scan when any port line is active, distinct F1/F7 decode. Real-keyboard ghosting check on the museum machine [Unconfirmed] |
| **2 MHz not usable** | Stay at 1 MHz; `sys_init` forces it. Firing table is spread over frames instead |
| VIC bank 3 / RAM under I/O behaviour | Load image ends ≤ `$BFFF`; `$E000+` buffers are runtime-only [Unconfirmed on real C128] |
| Integrator overflow or never-ending shot | Swept exhaustively in the model; step cap |
| Attract runs for hours | Soak test in VICE warp; no unbounded counters |
