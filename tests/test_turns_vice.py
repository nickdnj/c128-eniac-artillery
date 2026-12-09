#!/usr/bin/env python3
"""test_turns_vice.py - turn, score, input and docent logic of the SHIPPED
game, driven by injected joystick and key input (inj_magic = $A5).

Sessions (each a fresh x128):
 A  one human (Green) vs computer:
    title mode select wraps both ways; join times out after 10 s (Tan is the
    computer); elevation clamps at 0 and 90, charge at 20 and 99 under held
    input; the table is recomputed for the new charge; the inactive (Tan)
    joystick moves nothing and fires nothing; FIRE on both ports in the
    same frame fires exactly one shot; FIRE hammered during the flight fires
    nothing more; 45 s without input hands Green to the computer, which then
    fires.
 B  two humans:
    FIRE held on port 2 through Green's turn does not fire Tan's gun when its
    turn starts (a fresh press is needed); 10 misses each = CEASE FIRE, round
    drawn, no score; round 7 drawn at 2-2 = MATCH DRAWN, back to the title;
    a hit at 2-0 = Green wins the match 3-0.
 C  attract and docent keys:
    FIRE on port 2 during attract goes to the title; CTRL+C=+F1 held 20
    frames does nothing, held 40 frames restarts to the title (from aiming
    and from a flight); CTRL+C=+F7 held 40 frames resets (scores cleared,
    title); FIRE after the docent reset starts a normal game.
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ftvice import Vice, B, UP, DOWN, LEFT, RIGHT, FIRE, ST
from test_flight_vice import read_round, table

fails = []
passes = []


def check(name, cond, detail=""):
    print("  %-62s %s %s" % (name, "ok" if cond else "FAIL", detail))
    sys.stdout.flush()
    (passes if cond else fails).append(name)


def press(v, p1=0, p2=0, frames=3, keys=0):
    v.inject(p1=p1, p2=p2, keys=keys)
    v.frames(frames)
    v.inject()
    v.frames(2)


def session_a():
    print("A: one human vs computer")
    with Vice(out=os.path.join(B, "shot", "turns-a")) as v:
        v.wait_running()
        v.wait_state("TITLE")
        v.inject()
        m0 = v.b("mode")
        press(v, p1=RIGHT)
        check("title: RIGHT selects the next mode", v.b("mode") == (m0 + 1) & 3)
        for _ in range(3):
            press(v, p2=RIGHT)
        check("title: mode wraps 3 -> 0 (port 2 works too)", v.b("mode") == m0)
        press(v, p1=LEFT)
        check("title: LEFT wraps 0 -> 3", v.b("mode") == (m0 - 1) & 3)
        press(v, p1=RIGHT)
        v.pokes([("t_seed", [0x21, 0x43]), ("t_mode", [0])])
        v.warp(False)
        press(v, p1=FIRE)
        check("FIRE on port 1: join screen", v.b("g_state") == ST["JOIN"])
        f0 = v.w("frame")
        v.wait_state("INTRO", 60)
        f1 = v.w("frame")
        check("join times out after about 10 s", 570 <= (f1 - f0) % 65536 <= 700, "%d frames" % ((f1 - f0) % 65536))
        check("Green human, Tan computer", v.peek("human", 2) == [1, 0])
        v.warp(True)
        v.wait_state("AIM", 60)
        check("round 1: Green aims first", v.b("side") == 0)
        # clamps
        v.inject(p1=UP)
        v.frames(200)
        check("elevation clamps at 90", v.b("aim_ang") == 90)
        v.inject(p1=DOWN)
        v.frames(250)
        check("elevation clamps at 0", v.b("aim_ang") == 0)
        v.inject(p1=RIGHT)
        v.frames(250)
        check("charge clamps at 99", v.b("aim_chg") == 99)
        v.inject(p1=LEFT)
        v.frames(250)
        check("charge clamps at 20", v.b("aim_chg") == 20)
        v.inject()
        v.warp(False)
        v.frames(5)
        press(v, p1=RIGHT, frames=1)
        press(v, p1=UP, frames=1)
        check("one tap = one step", (v.b("aim_ang"), v.b("aim_chg")) == (1, 21), str((v.b("aim_ang"), v.b("aim_chg"))))
        v.wait(lambda: v.b("tb_ready") == 1, timeout=60, what="table")
        check("table recomputed for the new charge", v.b("tb_chg") == 21 and v.b("tb_shown") == 8)
        # inactive joystick
        a1, c1, shots = v.b("aim_ang+1"), v.b("aim_chg+1"), v.w("shots_tot")
        v.inject(p2=UP | RIGHT | FIRE)
        v.frames(120)
        v.inject(p2=FIRE)
        v.frames(10)
        v.inject()
        v.frames(10)
        check("Tan joystick ignored on Green's turn", (v.b("aim_ang+1"), v.b("aim_chg+1"), v.w("shots_tot"), v.b("g_state"), v.b("side")) == (a1, c1, shots, ST["AIM"], 0))
        check("... but its FIRE asks for Tan to join (late join)", v.peek("joinreq", 2) == [0, 1])
        v.poke("joinreq", 0, 0)                  # this session keeps Tan on the computer
        # simultaneous FIRE, hammering during the flight
        v.pokes([("aim_ang", [45]), ("aim_chg", [60])])
        v.inject(p1=FIRE, p2=FIRE)
        v.frames(3)
        for i in range(30):
            v.inject(p1=FIRE if i & 1 else 0, p2=FIRE if i & 1 else 0)
            v.frames(2)
        v.inject()
        v.poke("joinreq", 0, 0)
        v.wait(lambda: v.b("g_state") not in (ST["FLIGHT"], ST["IMPACT"]), timeout=120, what="end of shot")
        v.warp(True)
        check("FIRE on both ports + hammering = exactly one shot", v.w("shots_tot") == shots + 1 and v.b("lastshooter") == 0,
              "shots %d -> %d" % (shots, v.w("shots_tot")))
        # Tan (computer) shoots, back to Green: idle takeover
        v.wait(lambda: v.b("g_state") == ST["AIM"] and v.b("side") == 0, timeout=300, what="Green's next turn")
        f0 = v.w("frame")
        v.wait(lambda: v.b("human") == 0, timeout=300, what="takeover")
        f1 = v.w("frame")
        check("45 s idle: the computer takes Green", 2690 <= (f1 - f0) % 65536 <= 2800, "%d frames" % ((f1 - f0) % 65536))
        v.wait_state("FLIGHT", 120)
        check("... and fires", True)
        v.mon('screenshot "%s" 2' % os.path.join(B, "shot", "turns-a-takeover-vdc.png"), timeout=1)


def join_two(v, seed=(0x55, 0x66), mode=0):
    v.wait_running()
    v.wait_state("TITLE")
    v.inject()
    v.pokes([("t_seed", list(seed)), ("t_mode", [mode])])
    v.warp(False)
    press(v, p1=FIRE)
    v.wait_state("JOIN", 30)
    press(v, p2=FIRE)
    v.wait_state("INTRO", 30)
    v.warp(True)


def wait_aim(v, side=None):
    v.wait(lambda: v.b("g_state") == ST["AIM"] and (side is None or v.b("side") == side), timeout=600, what="aim")


def fire_side(v, side, a, c, hold_other=False):
    v.pokes([("aim_ang+%d" % side, [a]), ("aim_chg+%d" % side, [c])])
    other = FIRE if hold_other else 0
    if side == 0:
        v.inject(p1=FIRE, p2=other)
    else:
        v.inject(p2=FIRE, p1=other)
    v.wait_state("FLIGHT", 60)
    if hold_other:
        v.inject(p2=FIRE) if side == 0 else v.inject(p1=FIRE)
    else:
        v.inject()
    v.wait(lambda: v.b("g_state") not in (ST["FLIGHT"], ST["IMPACT"]), timeout=120, what="end of shot")


def miss_shot(v, side):
    """a shot the model says lands away from the enemy (angle/charge)"""
    r = read_round(v)
    for (a, c, res, xi, yi, st, maxy, onv, oni) in table(r, side):
        if res in (2, 3, 4, 5):
            return a, c
    raise RuntimeError("no miss found")


def hit_shot(v, side):
    r = read_round(v)
    for (a, c, res, xi, yi, st, maxy, onv, oni) in table(r, side):
        if res == 1:
            return a, c
    raise RuntimeError("no hit found")


def session_b():
    print("B: two humans")
    with Vice(out=os.path.join(B, "shot", "turns-b")) as v:
        join_two(v)
        check("both human", v.peek("human", 2) == [1, 1])
        wait_aim(v, 0)
        v.poke("t_wind", 0)
        # FIRE held on port 2 through Green's turn
        v.poke("t_freeze", 0xA5)
        v.held()
        a, c = miss_shot(v, 0)
        v.release()
        fire_side(v, 0, a, c, hold_other=True)
        wait_aim(v, 1)
        v.frames(200)
        check("held FIRE does not fire Tan's gun at its turn start", v.b("g_state") == ST["AIM"] and v.b("side") == 1)
        v.inject()
        v.frames(3)
        v.poke("t_freeze", 0xA5)
        v.held()
        a, c = miss_shot(v, 1)
        v.release()
        fire_side(v, 1, a, c)
        check("a fresh press fires", v.peek("shots", 2) == [1, 1], str(v.peek("shots", 2)))
        # cease fire: misses until 10 each
        d0, r0 = v.w("draws_tot"), v.b("round_no")
        n = 0
        while v.b("round_no") == r0 and n < 30:
            wait_aim(v)
            if v.b("round_no") != r0:
                break
            s = v.b("side")
            v.poke("t_freeze", 0xA5)
            v.held()
            a, c = miss_shot(v, s)
            v.release()
            fire_side(v, s, a, c)
            n += 1
            v.wait(lambda: v.b("g_state") in (ST["AIM"], ST["ROUND"], ST["INTRO"]), timeout=300, what="next")
            if v.b("g_state") == ST["ROUND"]:
                break
        check("10 shots each without a hit: CEASE FIRE", v.w("draws_tot") == d0 + 1 and n == 18, "%d more shots" % n)
        v.wait_state("INTRO", 120)
        check("round drawn: no score, next round", v.peek("score", 2) == [0, 0] and v.b("round_no") == r0 + 1)
        # round 7 drawn at 2-2: match drawn
        wait_aim(v)
        v.pokes([("score", [2, 2]), ("round_no", [7]), ("shots", [9, 9])])
        md = v.w("mdraws")
        for _ in range(2):
            wait_aim(v)
            s = v.b("side")
            v.poke("t_freeze", 0xA5)
            v.held()
            a, c = miss_shot(v, s)
            v.release()
            fire_side(v, s, a, c)
        v.wait_state("MATCH", 300)
        check("round 7 drawn at 2-2: THE BATTLE IS A DRAW", v.w("mdraws") == md + 1)
        v.vic_png(os.path.join(B, "shot", "turns-b-draw-vic.png"))
        v.mon('screenshot "%s" 2' % os.path.join(B, "shot", "turns-b-draw-vdc.png"), timeout=1)
        v.wait_state("TITLE", 120)
        check("after the match: title (not attract)", v.b("attract") == 0)
        # first to 3
        join_two(v, seed=(0x99, 0x11), mode=2)
        wait_aim(v, 0)
        v.pokes([("score", [2, 0])])
        v.poke("t_freeze", 0xA5)
        v.held()
        a, c = hit_shot(v, 0)
        v.release()
        fire_side(v, 0, a, c)
        v.wait_state("MATCH", 300)
        check("hit at 2-0: Green wins the match 3-0", v.peek("score", 2) == [3, 0])
        v.vic_png(os.path.join(B, "shot", "turns-b-win-vic.png"))
        v.mon('screenshot "%s" 2' % os.path.join(B, "shot", "turns-b-win-vdc.png"), timeout=1)


def session_c():
    print("C: attract exit and docent keys")
    with Vice(out=os.path.join(B, "shot", "turns-c")) as v:
        v.wait_running()
        v.wait_state("TITLE")
        v.inject()
        v.warp(False)
        v.poke("idle+1", 7)
        v.wait(lambda: v.b("attract") == 1, timeout=60, what="attract")
        v.wait_state("AIM", 120)
        press(v, p2=FIRE)
        check("attract: FIRE on port 2 -> title", v.b("g_state") == ST["TITLE"] and v.b("attract") == 0)
        v.poke("idle+1", 7)
        v.wait(lambda: v.b("attract") == 1, timeout=60, what="attract")
        press(v, p1=FIRE)
        check("attract: FIRE on port 1 -> title", v.b("g_state") == ST["TITLE"])
        # docent keys during a game
        press(v, p1=FIRE)
        v.wait_state("AIM", 120)
        dk = v.b("dk_count")
        v.inject(keys=1)
        v.frames(20)
        v.inject()
        v.frames(10)
        check("CTRL+C=+F1 held 20 frames: nothing", v.b("g_state") == ST["AIM"] and v.b("dk_count") == dk)
        v.inject(keys=1)
        v.frames(40)
        v.inject()
        v.frames(5)
        check("CTRL+C=+F1 held 40 frames while aiming: title", v.b("g_state") == ST["TITLE"] and v.b("dk_count") == dk + 1)
        press(v, p1=FIRE)
        v.wait_state("AIM", 120)
        v.pokes([("aim_ang", [80]), ("aim_chg", [99])])
        press(v, p1=FIRE)
        v.wait_state("FLIGHT", 60)
        v.inject(keys=1)
        v.frames(40)
        v.inject()
        v.frames(5)
        check("CTRL+C=+F1 during a flight: title", v.b("g_state") == ST["TITLE"] and v.b("sh_mask") == 0)
        check("sound and shell stopped", v.b("w_on") == 0)
        press(v, p1=FIRE)
        v.wait_state("AIM", 120)
        v.pokes([("score", [2, 1])])
        v.inject(keys=2)
        v.frames(40)
        v.inject()
        v.frames(5)
        check("CTRL+C=+F7 held: full reset to the title", v.b("g_state") == ST["TITLE"] and v.peek("score", 2) == [0, 0])
        press(v, p1=FIRE)
        v.wait_state("AIM", 120)
        check("a normal game starts after the reset", v.b("round_no") == 1 and v.peek("score", 2) == [0, 0])
        v.inject(keys=1)
        v.poke("idle+1", 0)
        v.uninject()
        v.frames(60)
        check("with injection off the keys do nothing (hooks inert)", v.b("g_state") == ST["AIM"])


def session_d():
    print("D: rapid input, frame budget, VDC not answering")
    with Vice(out=os.path.join(B, "shot", "turns-d")) as v:
        v.wait_running()
        v.wait_state("TITLE")
        v.inject()
        press(v, p1=FIRE)
        v.wait_state("AIM", 120)
        v.warp(False)
        dirs = [UP, DOWN, LEFT, RIGHT, UP | DOWN, LEFT | RIGHT, UP | LEFT, DOWN | RIGHT, UP | DOWN | LEFT | RIGHT]
        for i in range(300):
            v.inject(p1=dirs[i % len(dirs)])
        v.inject()
        v.frames(30)
        a, c = v.b("aim_ang"), v.b("aim_chg")
        v.frames(60)
        check("rapid mixed directions: angle/charge in range, no drift after release",
              0 <= a <= 90 and 20 <= c <= 99 and (v.b("aim_ang"), v.b("aim_chg")) == (a, c) and v.b("g_state") == ST["AIM"],
              "a=%d c=%d" % (a, c))
        v.warp(True)
        check("frame meter: no AIM/FLIGHT frame over budget so far", v.w("cyc_slow") == 0,
              "max %d cycles, %d slow" % (v.w("cyc_max"), v.w("cyc_slow")))
        v.poke("vdc_dead", 0xFF)
        v.frames(10)
        txt = "".join(chr(c + 64) if 1 <= c <= 26 else " " for c in v.peek(0xC000 + 6 * 40 + 2, 26))
        check("VDC not answering: error screen on the VIC, game stopped", v.b("g_state") == 11 and txt == "FIRING TABLE CANNOT START ",
              repr(txt))
        f = v.w("frame")
        v.frames(30)
        v.inject(p1=FIRE, p2=FIRE)
        v.frames(30)
        check("... and stays there (no one-screen fallback)", v.b("g_state") == 11 and v.w("frame") != f)
        v.vic_png(os.path.join(B, "shot", "turns-d-vdcfail-vic.png"))


def main():
    which = sys.argv[1:] or ["a", "b", "c", "d"]
    for w in which:
        {"a": session_a, "b": session_b, "c": session_c, "d": session_d}[w]()
    print("%d checks passed, %d failed" % (len(passes), len(fails)))
    for f in fails:
        print("FAIL:", f)
    print("PASS" if not fails else "FAIL")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
