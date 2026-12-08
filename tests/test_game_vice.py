#!/usr/bin/env python3
"""test_game_vice.py MODE [MATCHES] - computer-vs-computer playthroughs of
the SHIPPED game, start to finish, in one mode (0 land-land, 1 sea-sea,
2 land-sea, 3 sea-land).

Attract mode is started from the title (idle timer) with t_mode forcing the
mode. Watched all the way through every match:
  * the frame counter keeps moving (no hang), states are valid;
  * canary bytes around the variables intact, stack never deeper than 24
    bytes, no shell ever "lost" (MAXSTEPS), scores <= 3, round <= 7,
    shots <= 10 per side;
  * every round: both screens equal the game state (compositor check) at its
    first aim, screenshots of both screens (build/shot/game-M-*);
  * the match ends with a winner at 3 or after round 7 (draw if level), the
    history card follows and the next match starts;
  * frame meter: no aiming or flight frame longer than one NTSC frame.
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ftvice import Vice, B, ST
from ftcompose import check_screens

MODE = int(sys.argv[1]) if len(sys.argv) > 1 else 0
MATCHES = int(sys.argv[2]) if len(sys.argv) > 2 else 1
NAMES = ["land-land", "sea-sea", "land-sea", "sea-land"]


def main():
    fails = []
    shot = os.path.join(B, "shot", "game-%d" % MODE)
    t0 = time.time()
    with Vice(out=shot + "-end") as v:
        v.wait_running()
        v.wait_state("TITLE")
        v.pokes([("t_mode", [MODE]), ("t_seed", [0x77, 0x11 + MODE])])
        v.pokes([("idle", [0x00, 0x07])])          # 1792 frames idle: attract starts
        v.wait(lambda: v.b("attract") == 1, timeout=60, what="attract")
        v.poke("t_stop", 1)                        # the game holds at each turn start
        seen_rounds = set()
        last_frame = v.w("frame")
        last_move = time.time()
        rounds_info = []
        while v.w("matches") < MATCHES:
            st = v.b("g_state")
            f = v.w("frame")
            if f != last_frame:
                last_frame, last_move = f, time.time()
            elif time.time() - last_move > 20:
                fails.append("frame counter stopped (hang) in state %d" % st)
                break
            if v.b("canary1") != 0x5A or v.b("canary2") != 0xA5:
                fails.append("canary overwritten")
                break
            sp = v.b("sp_min")
            if sp < 0xFF - 24:
                fails.append("stack too deep: SP %02x" % sp)
                break
            sc, rn, sh = v.peek("score", 2), v.b("round_no"), v.peek("shots", 2)
            if max(sc) > 3 or rn > 7 or max(sh) > 10:
                fails.append("counter out of range: score %s round %d shots %s" % (sc, rn, sh))
                break
            if v.b("lostc"):
                fails.append("a shell was lost (MAXSTEPS)")
                break
            held = st == ST["AIM"] and v.b("t_held") == 0xA5
            if held and (v.w("matches"), rn) not in seen_rounds:
                seen_rounds.add((v.w("matches"), rn))
                if v.b("mode") != MODE:
                    fails.append("mode %d, wanted %d" % (v.b("mode"), MODE))
                bad = check_screens(v, label="round %d" % rn)
                if bad:
                    fails.append("round %d: %d screen cells differ: %s" % (rn, len(bad), bad[:3]))
                tag = "%s-m%d-r%d" % (shot, v.w("matches"), rn)
                v.vic_png(tag + "-vic.png")
                v.mon('screenshot "%s-vdc.png" 2' % tag, timeout=1)
                rounds_info.append((rn, sc))
                print("match %d round %d: score %d-%d, conditions wind %d temp idx %d alt idx %d" % (
                    v.w("matches") + 1, rn, sc[0], sc[1], (v.b("wind") ^ 0x80) - 0x80, v.b("tidx"), v.b("aidx")))
                sys.stdout.flush()
            if held:
                v.release()
                last_move = time.time()
            if st == ST["MATCH"]:
                sc = v.peek("score", 2)
                if not (max(sc) == 3 or rn == 7):
                    fails.append("match ended early: score %s round %d" % (sc, rn))
                if max(sc) == 3 and min(sc) == 3:
                    fails.append("both at 3")
                v.vic_png("%s-over-vic.png" % shot)
                v.mon('screenshot "%s-over-vdc.png" 2' % shot, timeout=1)
                print("match over: green %d tan %d after %d rounds" % (sc[0], sc[1], rn))
                v.wait(lambda: v.b("g_state") != ST["MATCH"], timeout=120, what="match screen to end")
            time.sleep(0.3)
        # the history card and the next attract match
        v.wait_state("HIST", 120)
        v.wait_state("INTRO", 300)
        print("history card shown, next match started; shots %d, hits %d, rounds drawn %d" % (
            v.w("shots_tot"), v.w("hits_tot"), v.w("draws_tot")))
        # frame budget (V-01): no aiming or flight frame longer than one NTSC frame
        print("frame meter: longest AIM/FLIGHT frame %d cycles (budget 17095), %d over" % (v.w("cyc_max"), v.w("cyc_slow")))
        if v.w("cyc_slow"):
            fails.append("%d AIM/FLIGHT frames over budget, longest %d cycles" % (v.w("cyc_slow"), v.w("cyc_max")))
    for f in fails:
        print("FAIL:", f)
    print("mode %s: %s (%.0f s)" % (NAMES[MODE], "PASS" if not fails else "FAIL", time.time() - t0))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
