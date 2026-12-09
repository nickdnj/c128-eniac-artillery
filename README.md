# FIRING TABLE: an ENIAC artillery duel for the dual-screen Commodore 128

![A Green shell leaves the left monitor and lands on the right one: DIRECT HIT!](docs/images/crossing.gif)

*One shot across both monitors, recorded in the VICE emulator: the Green gun fires on the left (80-column) screen, and the shell comes down on the Tan army on the right (40-column) screen.*

| Left monitor (80-column VDC): the Green army | Right monitor (40-column VIC): the Tan army |
|---|---|
| ![A Green shell climbing out of the left screen](docs/images/flight-vdc-43.png) | ![The same shell coming down on the right screen](docs/images/flight-vic-43.png) |

*One shell, two monitors: it leaves the Green gun on the left screen and comes down on the right one. VICE emulator screenshots, rescaled to 4:3.*

An original two-player artillery game for the Vintage Computer Federation museum's Commodore 128, which drives two monitors at once. Each army has its own screen and joystick. Take turns: set the gun's elevation and powder charge, then fire across both screens at the enemy gun or ship. The wind, the temperature and the altitude change every round. Before every shot the computer works out a **firing table** for the day's conditions, step by step, the way ENIAC did for the US Army in 1946, and shows it on your screen.

Requested by Jeff Brace (VCF) on 2026-12-07 for the museum's dual-screen C128. Written in 6502 assembly.

**Status:** passes its full automated test gate in the VICE x128 emulator (see [Testing](#testing)). **It has not run on a real C128 yet.** The first real run is the pre-museum checklist in [`docs/test-plan.md`](docs/test-plan.md#6-real-machine-pre-museum-checklist-print-this-page).

## Contents

- [How to play](#how-to-play)
- [Installing on a real C128 (step by step)](#installing-on-a-real-c128-step-by-step)
- [Volunteer keys](#volunteer-keys)
- [Running it in VICE](#running-it-in-vice)
- [How it works](#how-it-works)
- [Testing](#testing)
- [Building from source](#building-from-source)
- [Project layout](#project-layout)
- [Credits](#credits)

## How to play

| | Green army | Tan army |
|---|---|---|
| Screen | Left monitor (80 columns) | Right monitor (40 columns) |
| Joystick | Port 1 | Port 2 |

- **Up / down:** elevation, 0 to 90 degrees. **Left / right:** powder charge, 20 to 99. Hold to repeat.
- **FIRE:** fire. Only the army whose turn it is can aim or fire; the other joystick does nothing.
- **1 player:** press FIRE on your joystick at the title. The join screen gives the other army 10 seconds; press FIRE again to start against the computer at once.
- **2 players:** both press FIRE at the title, together or one after the other: after the first FIRE, the join screen tells the other army which joystick to use and counts down 10 seconds.
- **Join any time:** while the computer runs an army, that army's screen says `PRESS FIRE: JOIN`. Press FIRE on its joystick and the army is yours from its next turn (`TAN ARMY JOINS THE BATTLE!`).
- **Rounds:** turns alternate. Hit the enemy gun or ship to win the round. After 10 shots each with no hit it is CEASE FIRE and the round is drawn.
- **Match:** first to 3 round wins, or the best after 7 rounds (level = the battle is a draw).
- **Battlefields:** land against land, sea against sea, land against sea and sea against land. The terrain, the guns' positions and the conditions are new every round, and every battlefield has been checked to be winnable.
- **The firing table:** for the current charge it lists, for elevations 10 to 80, how far the shell goes (range at your gun's height), its time of flight and its highest point, under the round's wind, temperature and altitude. `>` marks the row nearest the target. Below it: the target's distance and height, and where your last shot landed.
- **Idle:** if a human gunner does nothing for 45 seconds, the computer takes that gun (press FIRE on that joystick to take it back). Left alone on the title for 30 seconds, the game plays itself (computer against computer, all four battlefields) with a short ENIAC history card between battles. FIRE on either joystick goes back to the title.

## Installing on a real C128 (step by step)

You need: a flat or D Commodore 128 (NTSC), a 40-column monitor (the museum uses a 1902) on the composite/video port, an 80-column RGBI monitor (the museum uses a 1084S) on the RGBI port, two joysticks, and a disk drive. The 16K VDC of the flat C128 is enough. The game loads into RAM and never writes to the disk.

### 1. Get the disk image

`release/firing-table.d64` (or `firing-table.d71`, the same program in 1571 format). Check it against `release/SHA256SUMS`. Then get it into a drive:

| If you have... | Do this |
|---|---|
| **An SD-card drive (SD2IEC, uIEC or similar)** | Copy the `.d64` to the SD card and mount it with the drive's buttons or menu. Note its device number. Easiest route. |
| **An Ultimate-II+, Ultimate 64 or Pi1541** | Put the `.d64` on its storage and mount it as drive 8. |
| **A real 1541/1571 and a ZoomFloppy or XUM1541 cable** | Write the image to a blank formatted disk with OpenCBM: `d64copy firing-table.d64 8` (or the `.d71` to a 1571). |

A plain file copy of the `.d64` onto a floppy does not work: the image must be written as a disk image.

### 2. Connect (power OFF)

- **80-column monitor on the LEFT** of the desk, on the RGBI port. **40-column monitor on the RIGHT**, on the video port.
- **Joystick in port 1 for the Green army (left screen), port 2 for the Tan army (right screen).**
- Drive on the serial cable, device 8 (if it is 9, type `U9` below instead of `U8`).

### 3. Load and run

1. Turn the monitors and the drive on, then the C128, in **C128 mode** (do not hold the C= key; the 40/80 key does not matter, the game uses both screens).
2. Type `DLOAD "FIRING TABLE",U8` and press RETURN. Wait for `READY.` (about 20 seconds from a 1571).
3. Type `RUN` and press RETURN. The title appears on both monitors.
4. **1 player:** press FIRE on one joystick. **2 players:** both press FIRE (the second player has 10 seconds after the first).

Do not touch anything while the drive light is on. To check the disk first: `DIRECTORY U8` shows one program, `FIRING TABLE`.

### 4. If something goes wrong

| Symptom | Likely cause |
|---|---|
| `FILE NOT FOUND` | Wrong device number (try `U9`) or a typo. Check with `DIRECTORY U8`. |
| The 40-column screen says **FIRING TABLE CANNOT START** | The 80-column chip did not answer. Switch off, wait 10 seconds, switch on, load again. The game does not run on one screen. |
| Blank or black-and-white 80-column screen | The 80-column monitor is on the wrong port or is not in RGBI mode. |
| Joystick does nothing | Green is port 1, Tan is port 2, and only the army whose turn it is can aim. |
| Always 1 player | v1.0 gave the second player only 3 seconds. Use v1.1 or later; in a battle, press FIRE on the computer's joystick to join. |
| Anything stuck | Hold CTRL + C= + F7 for half a second (full reset), or press the reset button and load again. |

RUN/STOP and RESTORE are switched off on purpose. The [real-machine checklist](docs/test-plan.md#6-real-machine-pre-museum-checklist-print-this-page) lists everything to try before the doors open.

## Volunteer keys

| Hold for half a second | Does |
|---|---|
| **CTRL + C= + F1** | Back to the title (abandons the current battle). |
| **CTRL + C= + F7** | Full reset: scores cleared, title. |

A joystick cannot trigger these by accident (C= is not on a joystick line, and the keys are ignored while the port-1 joystick is pushed). The printable intro card, [`docs/intro-card/firing-table-intro-card.pdf`](docs/intro-card/firing-table-intro-card.pdf), has the start-up steps for visitors and these keys in its footer.

## Running it in VICE

```sh
x128 -ntsc -drive8type 1571 -8 release/firing-table.d64 -keybuf 'dload"firing table",u8\nrun\n'
```

VICE opens a window per screen: the VDC window is the left monitor, the VIC window the right. Joystick ports are set in VICE's settings.

## How it works

- **One program** (6502 assembly, ca65/ld65, about 17 KB) with a BASIC `SYS` stub. It runs at 1 MHz with the ROMs switched out and no interrupts, one frame at a time from the raster. Both screens run in text mode with one shared custom character set: terrain, water, guns, ships, the soldiers and a 2x2 "quarter cell" set for shells and trails. The 80-column VDC is written cell by cell (no block copy or fill, which is unreliable on real VDCs).
- **One battlefield, 8 km wide, across both screens.** World x 0..319 (25 m a unit): the left half is the 80-column screen at 2 units a column, the right half the 40-column screen at 4 units a column, so both monitors show the same width of ground. A shell crossing the middle simply moves from one screen to the other.
- **The physics, ENIAC-style.** Every shell is integrated in small steps with integer maths: gravity, air drag (linear, scaled by air density from the temperature and altitude), and the wind acting on the shell's speed relative to the air. Linear drag is a simplification: ENIAC used measured drag tables, and the history card says so. The firing table runs the same integrator in the background, in the time left at the end of each frame, so what the table says is exactly what the gun does.
- **A C reference model** ([`tools/model/`](tools/model/)) does the same integer maths bit for bit. The tests compare the shipped game against it.
- **The computer gunner** reads its own firing table, picks an elevation by interpolating between rows, then corrects from where its last shot landed; its aim error shrinks with every shot, so children can beat it.

The design documents are in [`docs/`](docs/): [brief](docs/brief.md), [PRD](docs/PRD.md), [architecture](docs/architecture.md), [UX spec](docs/ux-spec.md), [test plan](docs/test-plan.md) and [dev plan](docs/dev-plan.md).

## Testing

Everything is tested in the VICE x128 emulator against the **same program that is on the disk**: the test hooks are a few RAM bytes that do nothing unless a test sets them. `make test` runs the release gate ([`tests/run_release.py`](tests/run_release.py)) and writes `build/logs/RESULTS.md`; `make release` refuses to copy a disk image the gate has not passed.

| Gate | What | Size |
|---|---|---|
| Build | two clean builds byte-identical; the program on both disk images equals the tested one | |
| Model | physics grid (every elevation x charge x wind x temperature/altitude x launch height), screen mapping, every generated battlefield winnable, table = flat flight | 13.1 million trajectories, 20,000 battlefields |
| 6502 vs model | the shipped integrator against the model, bit for bit | 305,760 flights |
| Generator | terrain, guns and conditions against the model | 1,600 battlefields (400 seeds x 4 modes) |
| Shots | real shots through the game, including every kind of edge case: blast-edge hits and misses, screen-seam crossings, shells above the top of the screen, off either edge, short shots | 160 shots; trails cell by cell and the LONG/SHORT result after every miss compared with the model |
| Players | choosing 1 or 2 players at real speed with human delays (6 and 8 s between the two FIRE presses), FIRE twice for 1 player, same-frame FIRE, the 10 s countdown, late join on the computer's joystick, attract; the words on both screens read back | 36 checks |
| Turns | title, join, clamps, inactive joystick, simultaneous FIRE, FIRE held across turns, idle takeover, cease fire, drawn round, drawn battle, first to 3, attract exit, volunteer keys, rapid input, the 80-column error screen | 39 checks |
| Playthroughs | computer vs computer in all four battlefields, start to finish, with screenshots of both screens and a cell-by-cell check of both screens against the game state | 4 modes x 2 battles |
| Frame budget | no aiming or flight frame longer than one NTSC frame (measured with a CIA timer in the game) | every frame of every test |
| Soak | attract mode for 6 emulated hours | ~130 battles |

What VICE cannot prove (the real keyboard matrix, the real VDC's timing, monitor colours, sound by ear, joysticks) is on the real-machine checklist.

## Building from source

Needs cc65 (ca65/ld65), VICE (x128, c1541), a C compiler and Python 3. On macOS: `brew install cc65 vice`.

```sh
make            # build/firing-table.prg, .d64, .d71
make test       # the release gate (about an hour; VICE runs in warp)
make release    # copy the tested images to release/ with SHA256SUMS
```

The intro card and the screenshots need Pillow, reportlab and qrcode:

```sh
python3 -m venv .venv && .venv/bin/pip install reportlab qrcode pillow
.venv/bin/python tests/make_shots.py
.venv/bin/python tools/make_intro_card.py docs/intro-card/firing-table-intro-card.pdf docs/images/flight-vdc-43.png docs/images/flight-vic-43.png
```

## Project layout

```
src/game/      the game: main (state machine), world (generator), phys (integrator, firing table),
               draw (compositor), objects (guns, ships, soldiers, shells), hud, input, sound, cpu
src/lib/       C128 library from Baby Pac-Man: BASIC stub, VDC access, screen printing, system setup
src/hw/        hardware definitions          src/linker/   ld65 memory layout
tools/         mkchars.py (charset), mktables.py (sine and air-density tables),
               model/ (C reference model and sweep), make_intro_card.py
tests/         VICE harness (ftvice.py, ftcompose.py) and the test suites, run_release.py
docs/          design documents, intro card, screenshots
release/       the tested disk images
```

## Changes

- **v1.1 (2026-12-09):** 2-player games work. The first run on the museum's real C128 always went 1-player: after the first FIRE the other army had only 3 seconds to press FIRE, the title did not say how to get 2 players, and once the computer had a gun nobody could take it back. Now the title says `1 PLAYER: PRESS FIRE` / `2 PLAYERS: BOTH PRESS FIRE`, the join screen names the other army's joystick port and counts down 10 seconds, FIRE twice starts 1-player at once, and FIRE on the computer's joystick during a battle hands that army to a person from its next turn. New gate test: `tests/test_join_vice.py`.
- **v1.0 (2026-12-08):** first release.

## Credits

Designed for the VCF museum at the request of Jeff Brace. Built by Nick DeMarco with Claude (Anthropic) as the developer: design documents, 6502 code, the reference model and the test suite. The machine-setup approach and the C128 library come from the [Baby Pac-Man for the C128](https://github.com/nickdnj/baby-pac-man-c128) project.

FIRING TABLE is an original game: its name, graphics, sounds and rules are our own.
