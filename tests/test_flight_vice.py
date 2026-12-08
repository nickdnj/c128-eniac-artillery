#!/usr/bin/env python3
"""test_flight_vice.py [SHOTS] - real shots in the SHIPPED game against the
model, in all four modes.

Both guns are human (input injection). For every shot the test sets angle,
charge and wind, reads the battlefield (heights after craters, gun
positions, conditions) and fires with an injected FIRE press. Checked:
  * result (hit / ground / water / off left / off right), landing x and y and
    step count equal the model's flight over the same terrain;
  * the shell's trail on screen equals the model's list of cells crossed,
    dot for dot, on both screens: this is the screen handoff check (every
    shot that crosses x 159/160 is a crossing test at its own height);
  * every playfield cell of BOTH screens (VDC read back from its RAM, VIC from
    screen and colour RAM) equals the compositor's answer for the state.
Shots are picked from the model's table of all 7280 angle x charge flights
on the current terrain, cycling through: hit at the blast edge, miss one
unit beyond it, direct hits in the air, shots off the left and right edge,
shots over the top of the screen, low shots into the ground or water near
the own gun, seam crossings, and random shots."""
import os
import random
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ftvice import Vice, B, FIRE, ST
from ftcompose import check_screens

SHOTS = int(sys.argv[1]) if __name__ == "__main__" and len(sys.argv) > 1 else 80
MODEL = os.path.join(B, "model")
R_NAMES = {1: "HIT", 2: "GROUND", 3: "WATER", 4: "OUT-LEFT", 5: "OUT-RIGHT", 6: "LOST"}


def read_round(v):
    st = v.peek("side_t", 2)
    return {"mode": v.b("mode"), "t0": st[0], "t1": st[1], "wind": (v.b("wind") ^ 0x80) - 0x80,
            "tidx": v.b("tidx"), "aidx": v.b("aidx"),
            "gx0": v.b("gxl") | v.b("gxh") << 8, "gx1": v.b("gxl+1") | v.b("gxh+1") << 8,
            "gy0": v.b("gy"), "gy1": v.b("gy+1"), "H": v.peek("H", 120), "ct": v.peek("CT", 120)}


def rtext(r):
    return "".join("%s=%s\n" % (k, ",".join(map(str, x)) if isinstance(x, list) else x) for k, x in r.items())


def model(r, side, a, c):
    out = subprocess.run([MODEL, "flyr", str(side), str(a), str(c)], input=rtext(r), capture_output=True, text=True, check=True).stdout
    d = {}
    for line in out.split("\n"):
        if "=" in line:
            k, val = line.split("=", 1)
            d[k] = val
    cells = {}
    for item in d["cells"].split(","):
        if item:
            wc, row, q = map(int, item.split(":"))
            cells[(wc, row)] = cells.get((wc, row), 0) | q
    return int(d["result"]), int(d["xi"]), int(d["yi"]), int(d["steps"]), cells


def table(r, side):
    out = subprocess.run([MODEL, "flyr", str(side), "all"], input=rtext(r), capture_output=True, text=True, check=True).stdout
    return [tuple(map(int, l.split())) for l in out.split("\n") if l]


def pick(kind, r, side, rows, rnd):
    e = 1 - side
    gx = r["gx%d" % e]
    blast = 6 if r["t%d" % e] == 0 else 9
    cand = []
    for (a, c, res, xi, yi, st, maxy, onv, oni) in rows:
        dx = abs(xi - gx)
        if kind == "edge-hit" and res == 1 and dx == blast:
            cand.append((a, c))
        elif kind == "edge-miss" and res in (2, 3) and dx == blast + 1:
            cand.append((a, c))
        elif kind == "air-hit" and res == 1 and yi >= r["H"][0] * 0 + (r["gy%d" % e] if r["t%d" % e] == 0 else 24) and dx <= 5:
            cand.append((a, c))
        elif kind == "off-far" and res == (5 if side == 0 else 4):
            cand.append((a, c))
        elif kind == "off-back" and res == (4 if side == 0 else 5):
            cand.append((a, c))
        elif kind == "over-top" and maxy >= 176 and res in (1, 2, 3):
            cand.append((a, c))
        elif kind == "short" and res in (2, 3) and st < 25:
            cand.append((a, c))
        elif kind == "seam" and onv and oni and res in (1, 2, 3):
            cand.append((a, c))
        elif kind == "random":
            cand.append((a, c))
    return rnd.choice(cand) if cand else None


KINDS = ["edge-hit", "edge-miss", "seam", "over-top", "off-far", "short", "off-back", "air-hit", "random", "random"]
if os.environ.get("FT_KINDS"):
    KINDS = os.environ["FT_KINDS"].split(",")


def main():
    rnd = random.Random(1945)
    fails = []
    counts = {}
    shot = 0
    with Vice(out=os.path.join(B, "shot", "flight-end")) as v:
        v.wait_running()
        v.wait_state("TITLE")
        mode = 0
        v.pokes([("t_seed", [0x34, 0x12]), ("t_mode", [mode]), ("t_wind", [0x80])])
        v.warp(False)                  # join both sides at real speed
        v.inject(p1=FIRE)
        v.frames(3)
        v.inject()
        v.wait_state("JOIN", 30)
        v.inject(p2=FIRE)
        v.frames(3)
        v.inject()
        v.wait_state("INTRO", 30)
        v.warp(True)
        v.poke("t_stop", 3)            # the game holds itself at each turn start and each landing
        kind_i = 0
        pending = None
        last = None
        while True:
            v.hold_at("AIM", 600)
            if last:                   # R-13: the LONG/SHORT result the game shows, vs the model's landing
                lside, lres, lxi, lgx, ltag = last
                kind, m = v.b("ls_kind+%d" % lside), v.w("ls_m+%d" % (2 * lside))
                if lres in (2, 3):
                    err = (lxi - lgx) if lside == 0 else (lgx - lxi)
                    want = (2 if err >= 0 else 3, (abs(err) * 25) & 0xFFFF)
                elif lres in (4, 5):
                    want = (4, m)
                else:
                    want = None        # a hit starts a new round (result cleared)
                if want and (kind, m) != want:
                    fails.append("%s: shown %s %d M, want %s %d M" % (ltag, {2: "LONG", 3: "SHORT", 4: "OFF"}.get(kind, kind), m,
                                                                     {2: "LONG", 3: "SHORT", 4: "OFF"}[want[0]], want[1]))
                last = None
            if pending:                # both screens == state, at the turn after the shot
                bad = check_screens(v, label=pending)
                if bad:
                    fails.append("%s: %d screen cells differ: %s" % (pending, len(bad), bad[:3]))
                if shot % 8 == 0:
                    v.vic_png(os.path.join(B, "shot", "flight-%03d-vic.png" % shot))
                    v.mon('screenshot "%s" 2' % os.path.join(B, "shot", "flight-%03d-vdc.png" % shot), timeout=1)
                pending = None
            if shot >= SHOTS:
                break
            side = v.b("side")
            if v.peek("human", 2) != [1, 1]:
                fails.append("a side became computer-controlled (human %s aidle %d state %d shots %s)" % (
                    v.peek("human", 2), v.w("aidle"), v.b("g_state"), v.peek("shots", 2)))
                break
            # one mode per quarter of the run, a new seed each round
            want_mode = min(3, shot * 4 // SHOTS)
            if want_mode != mode:
                mode = want_mode
                v.pokes([("t_mode", [mode]), ("t_seed", [rnd.randint(1, 65535) & 0xFF, rnd.randint(1, 255)])])
            v.pokes([("score", [0, 0]), ("round_no", [1])])      # keep the match going (match end: test_game)
            w = rnd.randint(-20, 20)
            v.pokes([("wind", [w]), ("t_wind", [w & 0xFF])])
            r = read_round(v)
            rows = table(r, side)
            kind = KINDS[kind_i % len(KINDS)]
            kind_i += 1
            p = pick(kind, r, side, rows, rnd)
            tries = 0
            while p is None and tries < 10:
                kind = KINDS[kind_i % len(KINDS)]
                kind_i += 1
                tries += 1
                p = pick(kind, r, side, rows, rnd)
            a, c = p
            v.pokes([("aim_ang+%d" % side, [a]), ("aim_chg+%d" % side, [c])])
            m_res, m_xi, m_yi, m_steps, m_cells = model(r, side, a, c)
            v.release()
            if side == 0:
                v.inject(p1=FIRE)
            else:
                v.inject(p2=FIRE)
            v.wait(lambda: v.b("g_state") in (ST["FLIGHT"], ST["IMPACT"]), timeout=60, poll=0.02, what="fired")
            v.inject()
            v.hold_at("IMPACT", 120)
            res, xi, yi, steps = v.b("last_res"), v.w("cx_xi"), v.w("cx_yi"), v.w("psteps")
            if yi >= 0x8000:
                yi -= 0x10000
            shot += 1
            counts[kind] = counts.get(kind, 0) + 1
            tag = "shot %d mode %d side %d %s a=%d c=%d w=%d" % (shot, r["mode"], side, kind, a, c, w)
            ok = res == m_res and steps == m_steps and (res >= 4 or (xi, yi) == (m_xi, m_yi))
            if not ok:
                fails.append("%s: 6502 %s xi %d yi %d steps %d / model %s xi %d yi %d steps %d" % (
                    tag, R_NAMES.get(res), xi, yi, steps, R_NAMES.get(m_res), m_xi, m_yi, m_steps))
            # trail = cells crossed (read now, before the next shot clears it)
            base = 0x7000 if side == 0 else 0x7D00
            tr = v.peek(base + 3 * 128, 22 * 128)
            got = {}
            for row in range(3, 25):
                for wc in range(120):
                    q = tr[(row - 3) * 128 + wc]
                    if q:
                        got[(wc, row)] = q
            if got != m_cells:
                diff = set(got.items()) ^ set(m_cells.items())
                extra = sorted(set(got.items()) - set(m_cells.items()))
                missing = sorted(set(m_cells.items()) - set(got.items()))
                fails.append("%s: trail differs in %d cells; 6502 only %s; model only %s; state %d" % (
                    tag, len(diff), extra[:6], missing[:6], v.b("g_state")))
            seam = any(wc == 79 for wc, _ in got) and any(wc == 80 for wc, _ in got)
            print("%-60s %-9s %s%s" % (tag, R_NAMES.get(res), "ok" if ok else "FAIL", " (seam)" if seam else ""))
            sys.stdout.flush()
            last = (side, m_res, m_xi, r["gx%d" % (1 - side)], tag)
            if shot % 4 == 0 or res == 1:
                pending = tag
            v.release()
    print("shots by kind:", counts)
    for f in fails:
        print("FAIL:", f)
    print("PASS" if not fails else "FAIL (%d)" % len(fails))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
