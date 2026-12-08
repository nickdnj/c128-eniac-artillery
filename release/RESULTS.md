# FIRING TABLE release gate

Run 2026-12-08 10:48, full, 27 min. **PASS**

| Gate | Result | Time | Last lines |
|---|---|---|---|
| G0 build | PASS | 0 s | two clean builds identical: yes<br>PRG on firing-table.d64 equals the tested PRG: yes<br>PRG on firing-table.d71 equals the tested PRG: yes<br>sha256 firing-table.prg f96a1d64d81b79b2994f198bf3530fb07bba6e43315b55c3af675a7b282c6632<br>sha256 firing-table.d64 aaadc921c57680472dd6201100de79203f99607bd947b9ec8f43535ecf60cf95<br>sha256 firing-table.d71 7581e5b00d7181eee23d4523c0767fd394cd6cdea67170b2f9ac9ef80d802a24 |
| G1 model sweep | PASS | 11 s | C rounds: 20000 rounds, 3535093 flights searched, worst search 445 shots<br>D firing table vs flat flight: 51200 rows equal<br>SWEEP PASSED |
| G2 6502 physics vs model | PASS | 1599 s | config k=48 wind=9 dir=1 y0=120 done, 305760 runs so far, 0 mismatches, 1599 s<br>305760 runs compared, 0 mismatches<br>PASS |
| G4 generator vs model | PASS | 363 s | 1600 rounds generated and compared, 0 mismatches<br>PASS |
| G3 shots and screen seam | PASS | 456 s | shot 160 mode 3 side 1 edge-miss a=38 c=51 w=11              WATER     ok (seam)<br>shots by kind: {'edge-hit': 19, 'edge-miss': 19, 'seam': 18, 'over-top': 18, 'off-far': 18, 'short': 13, 'air-hit': 18, 'random': 36, 'off-back': 1}<br>PASS |
| G5/G7 turns, scores, docent | PASS | 125 s |   ... and stays there (no one-screen fallback)                   ok <br>38 checks passed, 0 failed<br>PASS |
| G6 attract soak | PASS | 762 s | frame meter: longest AIM/FLIGHT frame 15475 cycles (budget 17095), 0 over<br>PASS<br>(762 s) |
| G5 mode 0 playthrough | PASS | 49 s | history card shown, next match started; shots 20, hits 8, rounds drawn 0<br>frame meter: longest AIM/FLIGHT frame 15256 cycles (budget 17095), 0 over<br>mode land-land: PASS (49 s) |
| G5 mode 1 playthrough | PASS | 58 s | history card shown, next match started; shots 21, hits 10, rounds drawn 0<br>frame meter: longest AIM/FLIGHT frame 15306 cycles (budget 17095), 0 over<br>mode sea-sea: PASS (58 s) |
| G5 mode 2 playthrough | PASS | 44 s | history card shown, next match started; shots 21, hits 7, rounds drawn 0<br>frame meter: longest AIM/FLIGHT frame 15302 cycles (budget 17095), 0 over<br>mode land-sea: PASS (44 s) |
| G5 mode 3 playthrough | PASS | 62 s | history card shown, next match started; shots 37, hits 9, rounds drawn 0<br>frame meter: longest AIM/FLIGHT frame 15319 cycles (budget 17095), 0 over<br>mode sea-land: PASS (62 s) |

Logs: build/logs/. Screenshots: build/shot/. The real-machine checklist (docs/test-plan.md section 6) is still required before the show (G8).
