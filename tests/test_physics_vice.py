#!/usr/bin/env python3
"""test_physics_vice.py [--quick] - the SHIPPED 6502 integrator against the C
reference model, bit for bit.

The game's sweep hook (t_sweep = $A5 on the title screen) flies every angle
in a range x every charge in a range from x = 160 with a given wind, drag k,
direction and muzzle height until y < 0, and leaves steps, x and y (24 bit)
for each run in RAM. The same runs go through tools/model (sweep). Every
record must be identical.

Configurations: drag k = 32, 43, 53 (the lightest, middle and densest air in
KTAB) x wind -20, 0, +20 x both directions x muzzle 24 and 128 px, every
angle 0-90 x every charge 20-99 (262,080 runs), plus 6 random configurations
(other k and wind values). --quick: k 32 / 53, wind +-20, one height."""
import os
import random
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ftvice import Vice, B

QUICK = "--quick" in sys.argv
MODEL = os.path.join(B, "model")


def model(a0, a1, c0, c1, wind, k, d, y0):
    out = subprocess.run([MODEL, "sweep", str(a0), str(a1), str(c0), str(c1), str(wind), str(k), str(d), str(y0)],
                         capture_output=True, text=True, check=True).stdout.split("\n")
    return [tuple(int(x, 16) if i else int(x) for i, x in enumerate(l.split())) for l in out if l]


def run():
    configs = []
    ks = (32, 53) if QUICK else (32, 43, 53)
    winds = (-20, 20) if QUICK else (-20, 0, 20)
    ys = (24,) if QUICK else (24, 128)
    for k in ks:
        for w in winds:
            for d in (0, 1):
                for y0 in ys:
                    configs.append((k, w, d, y0))
    rnd = random.Random(1946)
    for _ in range(2 if QUICK else 6):
        configs.append((rnd.randint(32, 53), rnd.randint(-20, 20), rnd.randint(0, 1), rnd.choice((24, 32, 40, 64, 96, 120))))
    total = bad = 0
    t0 = time.time()
    with Vice() as v:
        v.wait_running()
        v.wait_state("TITLE")
        for (k, w, d, y0) in configs:
            for a0 in range(0, 91, 11):
                a1 = min(90, a0 + 10)
                c0, c1 = 20, 99
                v.pokes([("sw_a0", [a0]), ("sw_a1", [a1]), ("sw_c0", [c0]), ("sw_c1", [c1]), ("sw_wind", [w]),
                         ("sw_k", [k]), ("sw_dir", [d]), ("sw_y0", [y0]), ("sw_done", [0]), ("t_sweep", [0xA5])])
                v.wait(lambda: v.b("sw_done") == 1, timeout=600, poll=0.2, what="sweep batch")
                n = v.w("sw_n")
                raw = v.peek(0xA400, n * 8)
                v.poke("sw_done", 0)
                want = model(a0, a1, c0, c1, w, k, d, y0)
                if n != len(want):
                    print("FAIL count", n, len(want))
                    bad += 1
                for i in range(min(n, len(want))):
                    r = raw[i * 8:i * 8 + 8]
                    got = (r[0] | r[1] << 8, r[2] | r[3] << 8 | r[4] << 16, r[5] | r[6] << 8 | r[7] << 16)
                    total += 1
                    if got != want[i]:
                        bad += 1
                        if bad < 20:
                            a = a0 + i // (c1 - c0 + 1)
                            c = c0 + i % (c1 - c0 + 1)
                            print("FAIL k%d w%d dir%d y0 %d angle %d charge %d: 6502 %s model %s" % (k, w, d, y0, a, c, got, want[i]))
            print("config k=%d wind=%d dir=%d y0=%d done, %d runs so far, %d mismatches, %.0f s" % (k, w, d, y0, total, bad, time.time() - t0))
            sys.stdout.flush()
    print("%d runs compared, %d mismatches" % (total, bad))
    print("PASS" if bad == 0 and total > 0 else "FAIL")
    return 0 if bad == 0 and total > 0 else 1


if __name__ == "__main__":
    sys.exit(run())
