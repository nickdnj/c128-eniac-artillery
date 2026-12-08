#!/usr/bin/env python3
"""make_shots.py - screenshots of the SHIPPED game for the README and the
intro card, written to docs/images/ (raw captures) and docs/images/*-43.png
(rescaled to 4:3, as a monitor shows them).

  title-vdc / title-vic       the title on both screens
  flight-vdc / flight-vic     a Green shell frozen in mid-air on the right
                              (VIC) screen after crossing from the left
                              (VDC) screen, firing table open
  aim-vdc / aim-vic           Tan's turn next, its firing table filled in

Needs pillow for the 4:3 copies (build/venv: see README).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ftvice import Vice, B, FIRE, ST, ROOT, UP, DOWN, LEFT, RIGHT
from test_flight_vice import read_round, table

OUT = os.path.join(ROOT, "docs", "images")


def grab(v, name):
    vic = os.path.join(OUT, name + "-vic.png")
    vdc = os.path.join(OUT, name + "-vdc.png")
    v.vic_png(vic)
    v.mon('screenshot "%s" 2' % vdc, timeout=2)
    return vdc, vic


def to43(paths):
    try:
        from PIL import Image
    except ImportError:
        print("no pillow: 4:3 copies skipped")
        return
    for p in paths:
        im = Image.open(p).convert("RGB")
        if "vdc" in p and im.size == (856, 240):
            im = im.crop((112, 19, 752, 219))      # VICE border off: the 640 x 200 picture
        w = im.width
        w = 640 if "vdc" in p else w
        im = im.resize((w * 2, w * 2 * 3 // 4), Image.NEAREST if "vic" in p else Image.BILINEAR)
        im.save(p.replace(".png", "-43.png"))


def join_two(v, seed, mode):
    v.pokes([("t_seed", list(seed)), ("t_mode", [mode])])
    v.warp(False)
    v.inject(p1=FIRE)
    v.frames(3)
    v.inject()
    v.wait_state("JOIN", 30)
    v.inject(p2=FIRE)
    v.frames(3)
    v.inject()
    v.wait_state("INTRO", 30)
    v.warp(True)


def main():
    os.makedirs(OUT, exist_ok=True)
    shots = []
    with Vice() as v:
        v.wait_running()
        v.wait_state("TITLE")
        v.inject()
        v.frames(60)
        shots += grab(v, "title")
        join_two(v, (0x3C, 0x5A), 0)
        v.wait(lambda: v.b("g_state") == ST["AIM"] and v.b("side") == 0, timeout=120, what="aim")
        v.poke("t_freeze", 0xA5)
        v.held()
        r = read_round(v)
        # a long shot that lands on the far side of the right screen
        best = None
        for (a, c, res, xi, yi, st, maxy, onv, oni) in table(r, 0):
            if res in (1, 2) and onv and oni and maxy < 170 and 40 <= a <= 60 and (best is None or st > best[2]):
                best = (a, c, st)
        a, c, st = best
        v.release()
        # steer with joystick taps (so the HUD and the table follow, as in play)
        v.warp(False)
        for _ in range(400):
            ga, gc = v.b("aim_ang"), v.b("aim_chg")
            d = (UP if ga < a else DOWN if ga > a else 0) | (RIGHT if gc < c else LEFT if gc > c else 0)
            if not d:
                break
            v.inject(p1=d)
            v.frames(2)
            v.inject()
            v.frames(2)
        v.warp(True)
        v.wait(lambda: v.b("tb_ready") == 1 and v.b("tb_shown") == 8, timeout=60, what="table")
        v.warp(False)
        v.inject(p1=FIRE)
        v.wait_state("FLIGHT", 30)
        v.inject()
        # freeze when the shell is three quarters of the way to its target
        v.wait(lambda: v.w("psteps") >= st * 3 // 4, timeout=60, poll=0.01, what="mid-flight")
        v.poke("t_freeze", 0xA5)
        v.held()
        v.frames(2)
        shots += grab(v, "flight")
        v.release()
        v.warp(True)
        # Tan's turn: aiming, firing table filling in
        v.wait(lambda: v.b("g_state") == ST["AIM"] and v.b("side") == 1, timeout=300, what="tan aim")
        v.wait(lambda: v.b("tb_ready") == 1 and v.b("tb_shown") == 8, timeout=60, what="table")
        v.frames(30)
        shots += grab(v, "aim")
    to43(shots)
    print("\n".join(shots))


if __name__ == "__main__":
    sys.exit(main())
