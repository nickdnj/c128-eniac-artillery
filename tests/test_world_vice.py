#!/usr/bin/env python3
"""test_world_vice.py [N] - the SHIPPED round generator against the model.

For N seeds (default 400) x 4 modes, the title-screen hook t_gen runs the
game's gen_round with that seed and mode. Terrain heights and types of all
120 columns, both gun positions and levels, wind, temperature, altitude,
island flag, the RNG state afterwards and the drag k of both guns must equal
tools/model 'gen'. Seeds include 0 (forced to 1), 1, $FFFF and powers of 2."""
import os
import random
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ftvice import Vice, B

N = int(sys.argv[1]) if len(sys.argv) > 1 else 400


def model(seed, mode):
    out = subprocess.run([os.path.join(B, "model"), "gen", str(seed), str(mode)], capture_output=True, text=True, check=True).stdout
    d = {}
    for line in out.split("\n"):
        if "=" in line:
            k, v = line.split("=", 1)
            d[k] = [int(x) for x in v.split(",")] if "," in v else int(v)
    return d


def main():
    seeds = [0, 1, 2, 0xFFFF, 0x8000, 0x7FFF] + [1 << i for i in range(16)]
    rnd = random.Random(128)
    while len(seeds) < N:
        seeds.append(rnd.randint(0, 0xFFFF))
    bad = n = 0
    with Vice() as v:
        v.wait_running()
        v.wait_state("TITLE")
        for seed in seeds:
            for mode in range(4):
                v.pokes([("t_seed", [seed & 0xFF, seed >> 8]), ("t_mode", [mode]), ("t_gen", [0xA5])])
                v.wait(lambda: v.b("t_gen") == 0, timeout=30, poll=0.02, what="gen")
                m = model(seed, mode)
                got = {
                    "H": v.peek("H", 120), "ct": v.peek("CT", 120),
                    "gx0": v.w("gxl") & 0xFF | v.b("gxh") << 8, "gx1": v.b("gxl+1") | v.b("gxh+1") << 8,
                    "gy0": v.b("gy"), "gy1": v.b("gy+1"), "wind": (v.b("wind") ^ 0x80) - 0x80,
                    "tidx": v.b("tidx"), "aidx": v.b("aidx"), "island": v.b("island"),
                    "rng": v.w("rng"), "k0": v.b("t_k0"), "k1": v.b("t_k1"),
                }
                n += 1
                diffs = [k for k in got if got[k] != m[k]]
                if diffs:
                    bad += 1
                    if bad < 15:
                        print("FAIL seed %d mode %d: %s" % (seed, mode, ", ".join("%s 6502=%s model=%s" % (k, got[k], m[k]) for k in diffs)))
        print("%d rounds generated and compared, %d mismatches" % (n, bad))
    print("PASS" if bad == 0 else "FAIL")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
