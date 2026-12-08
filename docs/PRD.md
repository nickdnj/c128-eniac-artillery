# PRD: FIRING TABLE — an ENIAC artillery duel (Commodore 128, dual screen)

**Version:** 1.0 (build-ready) · **Date:** 2026-12-08 · **Show:** Wednesday 2026-12-09
**Author:** Nick DeMarco with AI assistance (product-requirements agent)
**Requester:** Jeff Brace (VCF chairman), 2026-12-07, via Nick
**Source:** `docs/brief.md` is authoritative. Every number here is copied from it. If this PRD and the brief disagree, fix the PRD.

---

## 1. Problem and goal

The museum's Commodore 128 drives two monitors at once, and visitors rarely see that. Jeff wants an original two-player artillery duel that uses both screens and teaches how ENIAC computed artillery firing tables for the Army's Ballistic Research Laboratory. The shell is fired on one monitor and lands on the other.

**Goal:** a tested, original game that a visitor of any age can play in a few minutes, that runs on the floor all day without help, and that shows the C128 doing step-by-step trajectory integration, which is the job ENIAC was built for.

## 2. Users

| User | Needs |
|---|---|
| Museum visitors (all ages, first-timers, no instructions read) | Walk up, see motion on both screens, press FIRE, understand within seconds which gun and screen are theirs. Play alone against the computer or with a friend. |
| Docents (volunteers, not programmers) | The game runs unattended. A key chord that recovers it, which visitors cannot trigger by accident. Power/reset as the last resort. |
| Jeff Brace (requester) | An original, educational, working exhibit for the show on 2026-12-09. |
| Nick (volunteer builder) | One binary that was tested and can be handed over. A README so the museum can run it without him. |

## 3. Functional requirements

### 3.1 Screens and battlefield
- **FR-1.1** The battlefield is one continuous strip spanning both monitors. Left half = 80-column VDC screen (left monitor, 1084S); right half = 40-column VIC screen (right monitor, 1902).
- **FR-1.2** World x = 0..319 units (1 unit = 25 m, field 8 km). x 0..159 on the VDC (2 units per column), x 160..319 on the VIC (4 units per column), so both monitors show the same width of ground.
- **FR-1.3** Rows 0–2 are the HUD and rows 3..24 the playfield (176 px). A shell above the top edge is shown by a marker in its column on the HUD separator row.
- **FR-1.4** Shell and trail are drawn with 2×2 quadrant glyphs. Each side keeps its last trajectory on screen in its own colour until it fires again. The shell cell is drawn bright on top.
- **FR-1.5** Army men walk around each gun, cover their ears when it fires, run from nearby impacts, cheer on a win and wave a white flag on a loss.

### 3.2 Players and controls
- **FR-2.1** Green Army gun = joystick port 1, left screen. Tan Army gun = joystick port 2, right screen.
- **FR-2.2** On your turn: up/down sets elevation (0–90°), left/right sets charge (power 20–99), FIRE shoots.
- **FR-2.3** The inactive player's joystick is ignored.
- **FR-2.4** Title screen: FIRE on either joystick starts a game, and that side is human. The other side joins by pressing FIRE during a 3-second JOIN countdown; otherwise the computer plays it.
- **FR-2.5** A human idle for 45 s on their turn is replaced by the computer for that side.

### 3.3 Modes and conditions
- **FR-3.1** Modes: LAND-LAND (hills both sides, maybe a ridge between), SEA-SEA (water, ships, maybe an island), LAND-SEA and SEA-LAND (coast in the middle).
- **FR-3.2** Conditions per round: wind −20..+20 m/s, temperature −10..+40 °C, battlefield altitude 0..1500 m (land-to-land only; sea modes at sea level). Gun height adds to altitude. Wind gusts change ±2 m/s per turn.
- **FR-3.3** The terrain generator guarantees a solution. Ridges are capped so a high arc always clears, and a hit is always reachable within the charge range under every allowed wind.
- **FR-3.4** Impacts on land lower the height map (clamped to a floor) and guns resettle. Water splashes and leaves no crater.

### 3.4 Physics and firing table
- **FR-4.1** Fixed-point integration, 1 step = 1 frame: `vx -= drag(vx - wind)`, `vy -= g + drag(vy)`, `x += vx`, `y += vy`, with `drag(v) = sign(v) * ((|v| * k) >> 12)` and `k` from an air-density table indexed by temperature and altitude. Positions are 24-bit and velocities 16-bit, each with an 8-bit fraction. The game, the firing table and the reference model use the same integer maths.
- **FR-4.2** The game shows that drag is linear and simplified. ENIAC used measured drag functions.
- **FR-4.3** Before each shot the gunner's own screen shows a firing table for the current charge: elevations 10..80 in steps of 10, each with range at gun level (m), time of flight (s) and apex (m).
- **FR-4.4** The table is computed in the background, a few steps per frame, so rows visibly fill in under "COMPUTING...". It is recomputed every turn and whenever the charge changes.
- **FR-4.5** The HUD shows target range, height difference and the last shot result (LONG/SHORT n M).

### 3.5 Turns, scoring, termination
- **FR-5.1** Players alternate shots. Hitting the enemy gun or ship wins the round.
- **FR-5.2** Each side gets at most 10 shots per round, then CEASE FIRE and the round is drawn.
- **FR-5.3** Match: first to 3 round wins, or 7 rounds maximum. After 7 rounds the higher score wins; equal scores = MATCH DRAWN. Every game ends.

### 3.6 CPU player
- **FR-6.1** The CPU gunner reads its own firing table, interpolates an elevation for the target range, then corrects from its previous impact. Its random error shrinks with each shot.

### 3.7 Attract mode
- **FR-7.1** Computer vs computer, cycling through all four modes, with an ENIAC history card between matches.
- **FR-7.2** FIRE on either port goes to the title screen. Attract must run for hours.

### 3.8 Docent recovery keys
- **FR-8.1** RUN/STOP and RESTORE do nothing (NMI → RTI).
- **FR-8.2** **CTRL + C= + F1** held ½ s restarts to the title. **CTRL + C= + F7** held ½ s does a full reset (scores, attract). Power/reset is the hard fallback.
- **FR-8.3** A port-1 joystick cannot fake either chord (C= is not a joystick line).

### 3.9 Sound (SID)
- **FR-9.1** Gun boom, falling-shell whistle, explosion, splash, and an original short fanfare.

## 4. Non-functional requirements
- **NFR-1** Runs at 1 MHz. 2 MHz blanks the VIC, so it is not used. Raster-polled frame loop, no interrupts, ROMs banked out.
- **NFR-2** Assembly (ca65/ld65), one PRG with a BASIC stub `SYS 7184`. Reuses Baby Pac-Man `src/lib`.
- **NFR-3** Both screens in text mode with one shared custom charset. VIC bank 3: screen $C000, charset $C800. VDC: screen $0000, attributes $0800, charset $2000.
- **NFR-4** **No VDC block copy or fill** (corrupt on real hardware). Fits in a 16K VDC.
- **NFR-5** Stable for hours of attract mode with no drift, overflow or screen corruption.
- **NFR-6** NTSC, flat 1985 C128, two joystick ports.
- **NFR-7** The shipped PRG is the tested PRG. Test hooks are RAM flags poked over the VICE monitor: input injection behind a magic enable byte, seed/condition overrides, a physics-sweep mode. No special test builds.

## 5. Out of scope
- Air mode (deferred).
- High-score table.
- Saving anything to disk.

## 6. Acceptance criteria (brief QA list; a failing test blocks release)
- [ ] **AC-1 Physics sweep:** every angle (0–90) × charge (20–99) × wind (−20..20) × temperature × altitude in the C reference model (bit-exact copy of the 6502 maths). No overflow, every shot terminates, nothing plots out of bounds. The 6502 integrator matches the model bit for bit in VICE on all corner combinations plus a large random sample. (FR-4.1)
- [ ] **AC-2 Screen handoff** is correct at every crossing x and height, and for shells leaving the left/right edges and the top. (FR-1.2, FR-1.3)
- [ ] **AC-3 Terrain/target:** hits and misses at hit-box edges, ridge too high/too low, target at the world edges, shell starting next to a wall, craters next to and under guns, water vs land. Solution guarantee verified. (FR-3.3, FR-3.4)
- [ ] **AC-4 Every mode start to finish:** bot playthroughs in VICE, with screenshots of both screens. (FR-3.1)
- [ ] **AC-5 Turn/score logic:** draws, cease-fire, match draw, round limit, idle takeover, quick and simultaneous inputs, inactive-joystick inputs. (FR-2, FR-5)
- [ ] **AC-6 Attract soak** for hours of emulated time. (FR-7, NFR-5)
- [ ] **AC-7 Docent keys:** both chords work, RUN/STOP and RESTORE are inert, a joystick cannot fake a chord. (FR-8)
- [ ] **AC-8 Pre-museum checklist** passed on the real machine.
- [ ] **Deliverables:** tested `firing-table.d64` / `.d71`, intro card PDF, README with real-C128 install steps. Private GitHub repo; it goes public only after Nick says yes and a secrets check passes.

## 7. Originality
The video Jeff sent (C64 *Artillery Duel*) was used for the genre concept only. FIRING TABLE's name, art, sounds, terrain, rules and code are original. Nothing is copied from *Artillery Duel*. The ENIAC firing-table mechanic, the two-monitor battlefield and the army men are this project's own design.
