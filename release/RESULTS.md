# FIRING TABLE release gate

Run 2026-12-09 16:02, full, 23 min. **PASS**

| Gate | Result | Time | Last lines |
|---|---|---|---|
| G0 build | PASS | 0 s | two clean builds identical: yes<br>PRG on firing-table.d64 equals the tested PRG: yes<br>PRG on firing-table.d71 equals the tested PRG: yes<br>sha256 firing-table.prg 75b1eed5389f5e308777d706b4e94118d88c4d9147290c3ae4ae67ea5c0c843f<br>sha256 firing-table.d64 230205586e4c789ba8f0fc65dfadfecdb074656224ce8eb8e83fad9a4e3fd5ee<br>sha256 firing-table.d71 2a822eba79fa79c4014e912ba8778ba95986475a2989f5dfde7bfa4c1f4334c5 |
| G1 model sweep | PASS | 11 s | C rounds: 20000 rounds, 3535093 flights searched, worst search 445 shots<br>D firing table vs flat flight: 51200 rows equal<br>SWEEP PASSED |
| G2 6502 physics vs model | PASS | 1394 s | config k=48 wind=9 dir=1 y0=120 done, 305760 runs so far, 0 mismatches, 1394 s<br>305760 runs compared, 0 mismatches<br>PASS |
| G4 generator vs model | PASS | 335 s | 1600 rounds generated and compared, 0 mismatches<br>PASS |
| G3 shots and screen seam | PASS | 410 s | shot 160 mode 3 side 1 edge-miss a=38 c=51 w=11              WATER     ok (seam)<br>shots by kind: {'edge-hit': 19, 'edge-miss': 19, 'seam': 18, 'over-top': 18, 'off-far': 18, 'short': 13, 'air-hit': 18, 'random': 36, 'off-back': 1}<br>PASS |
| G5/G7 turns, scores, docent | PASS | 157 s |   ... and stays there (no one-screen fallback)                   ok <br>39 checks passed, 0 failed<br>PASS |
| G5 1 or 2 players, late join | PASS | 77 s |   FIRE in attract: title, nobody joined                          ok <br>36 checks passed, 0 failed<br>PASS |
| G6 attract soak | PASS | 628 s | frame meter: longest AIM/FLIGHT frame 15817 cycles (budget 17095), 0 over<br>PASS<br>(628 s) |
| G5 mode 0 playthrough | PASS | 44 s | history card shown, next match started; shots 20, hits 8, rounds drawn 0<br>frame meter: longest AIM/FLIGHT frame 15296 cycles (budget 17095), 0 over<br>mode land-land: PASS (44 s) |
| G5 mode 1 playthrough | PASS | 51 s | history card shown, next match started; shots 21, hits 10, rounds drawn 0<br>frame meter: longest AIM/FLIGHT frame 15363 cycles (budget 17095), 0 over<br>mode sea-sea: PASS (51 s) |
| G5 mode 2 playthrough | PASS | 40 s | history card shown, next match started; shots 21, hits 7, rounds drawn 0<br>frame meter: longest AIM/FLIGHT frame 15328 cycles (budget 17095), 0 over<br>mode land-sea: PASS (40 s) |
| G5 mode 3 playthrough | PASS | 55 s | history card shown, next match started; shots 37, hits 9, rounds drawn 0<br>frame meter: longest AIM/FLIGHT frame 15944 cycles (budget 17095), 0 over<br>mode sea-land: PASS (55 s) |

Logs: build/logs/. Screenshots: build/shot/. The real-machine checklist (docs/test-plan.md section 6) is still required before the show (G8).
