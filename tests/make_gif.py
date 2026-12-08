#!/usr/bin/env python3
"""make_gif.py - docs/images/crossing.gif: one Green shell flying from the
left monitor (80-column VDC) to the right monitor (40-column VIC), captured
from the SHIPPED game in VICE. The game is frozen every few integration
steps (t_freeze), both screens are captured, and the frames are laid out
side by side like the museum desk. Needs pillow (.venv, see README).
"""
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ftvice import Vice, B, FIRE, ST, ROOT, UP, DOWN, LEFT, RIGHT
from test_flight_vice import read_round, table

OUT = os.path.join(ROOT, "docs", "images", "crossing.gif")
TMP = os.path.join(B, "gif")
SW, SH = 480, 360               # each screen at 4:3
GAP = 28


def grab(v, i):
    vic = os.path.join(TMP, "f%03d-vic.png" % i)
    vdc = os.path.join(TMP, "f%03d-vdc.png" % i)
    v.vic_png(vic)
    v.mon('screenshot "%s" 2' % vdc, timeout=2)
    a = Image.open(vdc).convert("RGB")
    if a.size == (856, 240):
        a = a.crop((112, 19, 752, 219))
    b = Image.open(vic).convert("RGB")
    f = Image.new("RGB", (2 * SW + GAP + 16, SH + 16), (34, 34, 38))
    f.paste(a.resize((SW, SH), Image.BILINEAR), (8, 8))
    f.paste(b.resize((SW, SH), Image.NEAREST), (8 + SW + GAP, 8))
    return f


def main():
    os.makedirs(TMP, exist_ok=True)
    frames = []
    with Vice() as v:
        v.wait_running()
        v.wait_state("TITLE")
        v.inject()
        v.pokes([("t_seed", [0x3C, 0x5A]), ("t_mode", [0])])
        v.warp(False)
        v.inject(p1=FIRE)
        v.frames(3)
        v.inject()
        v.wait_state("JOIN", 30)
        v.inject(p2=FIRE)
        v.frames(3)
        v.inject()
        v.warp(True)
        v.poke("t_stop", 1)
        v.hold_at("AIM", 120)
        r = read_round(v)
        best = None
        for (a, c, res, xi, yi, st, maxy, onv, oni) in table(r, 0):
            if res == 1 and onv and oni and maxy < 170 and (best is None or st > best[2]):
                best = (a, c, st)
        if best is None:
            for (a, c, res, xi, yi, st, maxy, onv, oni) in table(r, 0):
                if res in (1, 2) and onv and oni and maxy < 170 and (best is None or st > best[2]):
                    best = (a, c, st)
        a, c, st = best
        v.poke("t_stop", 0)
        v.release()
        v.warp(False)
        for _ in range(400):            # steer with joystick taps, as a player would
            ga, gc = v.b("aim_ang"), v.b("aim_chg")
            d = (UP if ga < a else DOWN if ga > a else 0) | (RIGHT if gc < c else LEFT if gc > c else 0)
            if not d:
                break
            v.inject(p1=d)
            v.frames(2)
            v.inject()
            v.frames(2)
        v.wait(lambda: v.b("tb_ready") == 1 and v.b("tb_shown") == 8 and v.b("tb_half") == 0, timeout=60, what="table")
        v.frames(10)
        aim = grab(v, 0)
        frames += [aim] * 6
        v.poke("t_stop", 2)
        v.inject(p1=FIRE)
        v.wait(lambda: v.b("g_state") in (ST["FLIGHT"], ST["IMPACT"]), timeout=30, poll=0.01, what="fire")
        v.inject()
        step = max(3, st // 30)
        k = step
        i = 1
        while True:
            v.wait(lambda: v.w("psteps") >= k or v.b("g_state") == ST["IMPACT"], timeout=30, poll=0.005, what="step")
            v.poke("t_freeze", 0xA5)
            v.held()
            frames.append(grab(v, i))
            i += 1
            if v.b("g_state") == ST["IMPACT"]:
                break
            v.release()
            k += step
        # the result: let the impact play, grab a few frames of the explosion
        v.poke("t_stop", 0)
        v.release()
        for j in range(5):
            v.frames(8)
            v.poke("t_freeze", 0xA5)
            v.held()
            frames.append(grab(v, i))
            i += 1
            v.release()
    durations = [120] * 6 + [70] * (len(frames) - 11) + [140] * 4 + [2200]
    durations = durations[:len(frames)]
    pal = [f.quantize(colors=32, method=Image.Quantize.MEDIANCUT) for f in frames]
    pal[0].save(OUT, save_all=True, append_images=pal[1:], duration=durations, loop=0, optimize=True)
    print("wrote %s: %d frames, %d KB" % (OUT, len(frames), os.path.getsize(OUT) // 1024))


if __name__ == "__main__":
    sys.exit(main())
