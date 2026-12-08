# FIRING TABLE — design brief (2026-12-08)

Source request: Jeff Brace (VCF chairman), 2026-12-07, via Nick. Museum show: **Wednesday 2026-12-09**.
This brief is the orchestrator's synthesis of the request plus the Baby Pac-Man lessons. The PRD,
architecture, UX spec and test plan expand it; where they disagree, the later doc wins and this
brief is updated.

## The ask

An original two-player artillery duel for the museum's dual-screen Commodore 128, built around how
ENIAC computed artillery firing tables. One player per screen. The shell flies from one screen
across to the other. Randomised wind, temperature and elevation. Modes: land-to-land, sea-to-sea,
land-to-sea, sea-to-land (air: later). Army men running around. Reference video (C64 *Artillery
Duel*) is for concepts only: our name, art, sounds and terrain are our own.

## Hardware (same machine as Baby Pac-Man)

Flat 1985 C128, 16K VDC. 1902 monitor (40-col VIC) and 1084S (80-col VDC). On the museum desk the
VDC monitor is on the **left** and the VIC monitor on the **right** (standing layout rule from
Baby Pac-Man). Two joystick ports. NTSC.

## Game in one paragraph

**FIRING TABLE — an ENIAC artillery duel.** The battlefield is one continuous strip of land/sea
spanning both monitors: the left half is the 80-column screen, the right half the 40-column screen.
The **Green Army** gun (joystick port 1) sits on the left screen; the **Tan Army** gun (port 2) on
the right screen — toy-soldier colours. Players take turns: up/down sets elevation (0–90°),
left/right sets charge (power 20–99), FIRE shoots. Before each shot the C128 **computes a firing
table** for the current wind, temperature and altitude by numerically integrating trajectories step
by step — exactly the job ENIAC did for the Army's Ballistic Research Laboratory — and shows it on
the gunner's own screen: rows of elevation → range, time of flight and apex. The gunner reads the
table against the target range, picks an elevation, fires, watches the shell's plotted trajectory
cross the bezel onto the other monitor, and corrects ("SHORT 200 M"). Hit the enemy gun or ship to
win the round. First to 3 wins the match. Little army men walk around each gun, cover their ears
when it fires, run from nearby impacts, cheer on a win and wave a white flag on a loss.

## Decisions

- **Assembly, ca65/ld65, one PRG**, BASIC stub `SYS 7184`, ROMs banked out, no interrupts, raster
  polled frame loop, 1 MHz (2 MHz blanks the VIC). Reuse Baby Pac-Man `src/lib` (vdc.s, sys.s,
  screen.s, stub, linker cfg).
- **Both screens in text mode with one shared custom charset** (VIC bank 3: screen $C000, charset
  $C800; VDC: screen $0000, attributes $0800, charset $2000). **No VDC block copy/fill** (corrupt on
  real hardware). 16K VDC is enough.
- **World model:** x = 0..319 world units (1 unit = 25 m, field 8 km). x 0..159 → VDC (2 units per
  column), x 160..319 → VIC (4 units per column), so both monitors show the same width of ground.
  y in pixels, 0 = bottom of row 24; playfield rows 3..24 (176 px); rows 0–2 HUD. Shells may go above
  the top: a marker shows their column on the HUD separator row.
- **Shell and trail are drawn with 2×2 quadrant glyphs** (char = base + 4-bit mask), so trail dots in
  one cell combine by OR. Each side keeps its last trajectory on screen (its own colour) until it
  fires again. Shell cell drawn bright on top.
- **Cell compositor:** every cell's glyph is computed from layers: object map (guns, ships, soldiers,
  explosions) > trail masks > terrain/sky/water from the height map. One code path for both screens.
- **Physics (fixed point, same integer maths in game, firing table, reference model):**
  x,y 24-bit (8-bit fraction), vx,vy 16-bit (8-bit fraction) per step (1 step = 1 frame).
  Each step: `vx -= drag(vx - wind)`, `vy -= g + drag(vy)`, `x += vx`, `y += vy`, with
  `drag(v) = sign(v) * ((|v| * k) >> 12)` and `k` from a table of air density by temperature and
  altitude. Linear drag (ENIAC used measured drag functions; ours is simplified and says so).
- **Firing table:** for the current charge, elevations 10..80 in steps of 10: range at gun level (m),
  time of flight (s), apex (m). Computed in the background a few steps per frame so rows visibly fill
  in ("COMPUTING..."). Recomputed every turn (wind gusts change ±2 m/s per turn) and when the charge
  changes. Target range and height difference shown. Last shot result shown (LONG/SHORT n M).
- **Conditions per round:** wind −20..+20 m/s, temperature −10..+40 °C, battlefield altitude
  0..1500 m (land-to-land only; sea modes at sea level). Gun height adds to altitude.
- **Modes:** LAND-LAND (hills both sides, maybe a ridge between), SEA-SEA (water, ships, maybe an
  island), LAND-SEA, SEA-LAND (coast in the middle). Air mode deferred.
- **Terrain generator guarantees a solution**: ridges are capped so a high arc always clears, and a
  hit is always reachable within the charge range under every allowed wind. Tested.
- **Craters:** impacts on land lower the height map (clamped to a floor); guns resettle. Water
  splashes, no crater.
- **Round end:** enemy hit → round won. Each side gets max 10 shots per round, then CEASE FIRE (round
  drawn). Match: first to 3 round wins, or 7 rounds max → higher score wins, equal = MATCH DRAWN.
  Guarantees every game ends.
- **Players:** title screen; FIRE on either joystick starts; that side is human, the other side
  joins by pressing FIRE during a 3-second JOIN countdown, else the computer plays it. A human idle
  45 s on their turn → computer takes that side. CPU gunner reads its own firing table (interpolates
  the elevation), then corrects from the previous impact; random error shrinks each shot.
  Inactive player's joystick is ignored.
- **Attract mode:** computer vs computer, cycling all four modes, with an ENIAC history card between
  matches. FIRE on either port drops to the title. Must run for hours.
- **Docent recovery keys:** RUN/STOP and RESTORE do nothing (NMI → RTI). **CTRL + C= + F1** held
  ½ s = restart to title. **CTRL + C= + F7** held ½ s = full reset (scores, attract). Power/reset is
  the hard fallback. Chord must not be fakeable by a port-1 joystick (C= is not a joystick line).
- **Sound (SID):** gun boom, falling-shell whistle, explosion, splash, original short fanfare.
- **Test what you ship:** one binary. Test hooks are RAM flags poked over the VICE monitor
  (input injection with a magic enable byte, seed/condition overrides, a physics-sweep mode).
  Baby Pac-Man tested special AUTOPLAY builds; this time the shipped PRG is the tested PRG.

## QA (top priority — Baby Pac-Man shipped a maze bug the happy-path tests missed)

A failing test blocks the release. Required coverage:
1. **Physics sweep**: every angle (0–90) × charge (20–99) × wind (−20..20) × temperature × altitude
   in the reference model (C, bit-exact copy of the 6502 maths): no overflow, terminates, never
   plots out of bounds. Bit-exactness of the 6502 integrator vs the model checked in VICE on all
   corner combinations plus a large random sample.
2. **Screen handoff** at every crossing x and height; shells leaving left/right edges and the top.
3. **Terrain/target**: hits and misses at the hit-box edges, ridge too high/too low, target at the
   world edges, shell starting next to a wall, craters next to and under guns, water vs land.
4. **Every mode start to finish** (bot playthroughs in VICE, screenshots of both screens).
5. **Turn/score logic**: draws, cease-fire, match draw, round limit, idle takeover, quick and
   simultaneous inputs, inactive-joystick inputs.
6. **Attract soak** for hours of emulated time.
7. **Docent keys.**
8. **Pre-museum checklist** for the real machine.

## Deliverables by Wednesday

Tested disk image (`firing-table.d64` / `.d71`), intro card PDF, README with real-C128 install
steps. Private GitHub repo; public only after Nick says yes and a secrets check.
