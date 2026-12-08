#!/usr/bin/env python3
"""test_soak_vice.py [HOURS] - attract mode of the SHIPPED game left running
for HOURS of emulated time (default 6), in warp.

Attract mode is what the museum floor shows all day. Watched throughout:
  * the frame counter keeps moving (no hang, no crash to BASIC/monitor);
  * g_state always valid, attract never drops out on its own;
  * canary bytes intact, stack never deeper than 24 bytes below $FF;
  * no shell ever lost (MAXSTEPS), scores <= 3, round <= 7, shots <= 10;
  * matches keep finishing (at most 30 emulated minutes apart), the
    history card shows between matches, all four modes come round;
  * frame meter: no aiming or flight frame longer than one NTSC frame;
  * at the first aim of every 5th match both screens equal the game state
    (compositor check) and are saved (build/shot/soak-*).
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ftvice import Vice, B, ST
from ftcompose import check_screens

HOURS = float(sys.argv[1]) if len(sys.argv) > 1 else 6.0
FPS = 60                                   # NTSC frames per emulated second
NAMES = ["land-land", "sea-sea", "land-sea", "sea-land"]


def main():
    fails = []
    t0 = time.time()
    want = int(HOURS * 3600 * FPS)
    shot = os.path.join(B, "shot", "soak")
    with Vice(out=shot + "-end") as v:
        v.wait_running()
        v.wait_state("TITLE")
        v.pokes([("idle", [0x00, 0x07])])      # attract starts now
        v.wait(lambda: v.b("attract") == 1, timeout=60, what="attract")
        total = 0
        last_f = v.w("frame")
        last_move = time.time()
        m_last, m_frame = v.w("matches"), 0
        hist_seen = set()                  # matches after which the history card was seen
        checked = set()
        next_report = 0
        modes = set()
        while total < want:
            time.sleep(0.5)
            f = v.w("frame")
            d = (f - last_f) % 65536
            last_f = f
            total += d
            st = v.b("g_state")
            if d:
                last_move = time.time()
            elif time.time() - last_move > 20:
                fails.append("frame counter stopped (hang) in state %d after %.2f h" % (st, total / FPS / 3600))
                break
            if not 1 <= st <= 9:
                fails.append("bad state %d" % st)
                break
            if v.b("attract") != 1:
                fails.append("attract dropped out (state %d)" % st)
                break
            if v.b("canary1") != 0x5A or v.b("canary2") != 0xA5:
                fails.append("canary overwritten")
                break
            sp = v.b("sp_min")
            if sp < 0xFF - 24:
                fails.append("stack too deep: SP %02x" % sp)
                break
            if v.b("lostc"):
                fails.append("a shell was lost (MAXSTEPS)")
                break
            sc, rn, sh = v.peek("score", 2), v.b("round_no"), v.peek("shots", 2)
            if max(sc) > 3 or rn > 7 or max(sh) > 10:
                fails.append("counter out of range: score %s round %d shots %s" % (sc, rn, sh))
                break
            if st == ST["HIST"]:
                hist_seen.add(v.w("matches"))
            m = v.w("matches")
            modes.add(v.b("mode"))
            if m != m_last:
                m_last, m_frame = m, total
            elif total - m_frame > 30 * 60 * FPS:
                fails.append("no match finished in 30 emulated minutes (state %d)" % st)
                break
            if m % 5 == 0 and m not in checked and not v.b("t_stop"):
                v.poke("t_stop", 1)                # hold at the next turn start for a screen check
            if st == ST["AIM"] and v.b("t_held") == 0xA5 and v.b("t_stop"):
                checked.add(m)
                v.poke("t_stop", 0)
                bad = check_screens(v, label="match %d" % m)
                if bad:
                    fails.append("match %d: %d screen cells differ: %s" % (m, len(bad), bad[:3]))
                v.vic_png("%s-%03d-vic.png" % (shot, m))
                v.mon('screenshot "%s-%03d-vdc.png" 2' % (shot, m), timeout=1)
                v.release()
                last_move = time.time()
            if total >= next_report:
                next_report += 30 * 60 * FPS
                print("%5.2f h emulated (%4.0f s real): matches %d, rounds %d, shots %d, hits %d, rounds drawn %d, "
                      "matches drawn %d, modes %s, SP min %02x" % (
                          total / FPS / 3600, time.time() - t0, m, v.w("rounds"), v.w("shots_tot"), v.w("hits_tot"),
                          v.w("draws_tot"), v.w("mdraws"), "".join(str(x) for x in sorted(modes)), sp))
                sys.stdout.flush()
        hours = total / FPS / 3600
        m = v.w("matches")
        if not fails:
            if modes != {0, 1, 2, 3}:
                fails.append("modes seen %s, not all four" % sorted(modes))
            # the card is on for 14 emulated s, about 0.3 s of real time in warp, and this
            # loop samples every 0.5 s: it sees some cards, not all. Every card is checked
            # one by one in test_game_vice; here it must keep coming round all night.
            if len(hist_seen) < m // 4 or max(hist_seen | {0}) < m - 10:
                fails.append("history card seen after %d of %d matches, last after match %d" % (
                    len(hist_seen), m, max(hist_seen | {0})))
            else:
                print("history card seen after %d of %d matches (sampled), last after match %d" % (
                    len(hist_seen), m, max(hist_seen)))
            if m < hours * 4:
                fails.append("only %d matches in %.1f h" % (m, hours))
        print("soak: %.2f emulated hours, %d matches, %d rounds, %d shots, %d hits" % (
            hours, m, v.w("rounds"), v.w("shots_tot"), v.w("hits_tot")))
        print("frame meter: longest AIM/FLIGHT frame %d cycles (budget 17095), %d over" % (v.w("cyc_max"), v.w("cyc_slow")))
        if v.w("cyc_slow") and not any("hang" in f for f in fails):
            fails.append("%d AIM/FLIGHT frames over budget, longest %d cycles" % (v.w("cyc_slow"), v.w("cyc_max")))
    for f in fails:
        print("FAIL:", f)
    print("PASS" if not fails else "FAIL")
    print("(%.0f s)" % (time.time() - t0))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
