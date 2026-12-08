# Dev plan: FIRING TABLE

One day, one developer (Claude, building on Baby Pac-Man's C128 setup), for Nick's museum visit on Wednesday 2026-12-09. Docs first, then build in thin vertical slices, each one testable in VICE before the next.

## Milestones (all done 2026-12-08)

| # | Slice | Done when |
|---|---|---|
| 1 | Docs: brief, PRD, architecture, UX spec, test plan | Short, consistent, in `docs/` |
| 2 | Skeleton: Baby Pac-Man library, linker config, BASIC stub, both screens up with the custom charset | Title on both screens in VICE |
| 3 | C reference model + sweep (physics, mapping, generator, table) | Sweep passes on 5,000 seeds |
| 4 | Generator and drawing: terrain, water, guns, ships, compositor | World test: 6502 generator = model |
| 5 | Physics and flight: integrator, collisions, trails, seam crossing | Physics test: 6502 = model bit for bit; flight test passes |
| 6 | Game flow: title, join, turns, rounds, match, attract, history card, CPU gunner, sound, army men | Every mode plays start to finish |
| 7 | Input and safety: docent chord, idle takeover, VDC-dead screen, RESTORE harmless | Turn test passes |
| 8 | Performance: frame meter, time-boxed background work | No AIM/FLIGHT frame over budget |
| 9 | Release: `make test` gate, disk images, README, intro card | Gate passes; images in `release/` |
| 10 | Real machine | Section 6 of the test plan signed at the museum |

## Rules followed

- The tested binary is the shipped binary: test hooks are RAM bytes, no test build.
- A failing test blocks the release. Every failure was either fixed in the game or shown to be a test race and fixed in the harness (the harness now never relies on timing: the game holds itself at turn starts and landings, `t_stop`).
- No VDC block copy or fill. No demo fallback: if the VDC does not answer, the game says so and stops.

## After the museum

- Run the real-machine checklist and record what differs from VICE (colours, VDC timing, keyboard chord).
- Open items from test-plan §8 (human-play soak, forced corner conditions, 2 MHz sampling).
- Hand ownership to the museum: the volunteers' card and README are the operating manual; Nick only for code changes.
