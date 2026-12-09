#!/usr/bin/env python3
"""test_join_vice.py - choosing 1 or 2 players in the SHIPPED game, driven the
way people at the museum do it: at real speed, with human delays between the
two FIRE presses, and with the words on both screens read back.

v1.0 bug (found on the real C128, 2026-12-09): after the first FIRE the other
army had 3 s to press FIRE, nothing on the title said how to get 2 players,
and once the computer had a gun nobody could take it back. Every game went
1-player.

 J1 title says how to get 1 and 2 players, on both screens
 J2 Green first, Tan presses FIRE 6 s later: 2 players; both joysticks aim
    their own gun; the join screen names the other army's port
 J3 Tan first, Green presses FIRE 8 s later: 2 players
 J4 FIRE twice on one joystick: 1 player at once; the computer's screen
    says PRESS FIRE: JOIN
 J5 late join: FIRE on the computer's joystick during the battle; that army
    is human from its next turn, aims with its joystick and fires
 J6 both press FIRE on the title in the same frame: 2 players
 J7 nobody presses: the join screen counts down 10 s, then 1 player
 J8 attract: FIRE goes to the title and joins nobody
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ftvice import Vice, B, UP, FIRE, ST
from test_turns_vice import press, wait_aim, fire_side, miss_shot

fails = []
passes = []


def check(name, cond, detail=""):
    print("  %-62s %s %s" % (name, "ok" if cond else "FAIL", detail))
    sys.stdout.flush()
    (passes if cond else fails).append(name)


def dec(codes):
    """screen codes -> text (letters are screen codes 1-26)"""
    out = []
    for c in codes:
        c &= 0x7F
        out.append(chr(c + 64) if 1 <= c <= 26 else chr(c) if 32 <= c < 64 else " ")
    return "".join(out)


def vic_text(v):
    scr, _ = v.vic_rows()
    return [dec(scr[r * 40:(r + 1) * 40]) for r in range(25)]


def vdc_text(v, row):
    codes, _ = v.vdc_row(row)
    return dec(codes)


def on_vic(v, s):
    return any(s in line for line in vic_text(v))


def to_title(v):
    """the docent restart (CTRL+C=+F1 held), as a volunteer would"""
    v.inject(keys=1)
    v.frames(40)
    v.inject()
    v.wait_state("TITLE", 60)
    v.frames(5)


def main():
    with Vice(out=os.path.join(B, "shot", "join")) as v:
        v.wait_running()
        v.wait_state("TITLE")
        v.inject()
        v.warp(False)
        v.frames(10)

        print("J1: the title says how to get 1 and 2 players")
        check("VIC title: 1 PLAYER: PRESS FIRE", on_vic(v, "1 PLAYER: PRESS FIRE"))
        check("VIC title: 2 PLAYERS: BOTH PRESS FIRE", on_vic(v, "2 PLAYERS: BOTH PRESS FIRE"))
        check("VDC title: 1 PLAYER / 2 PLAYERS line", "2 PLAYERS: BOTH PRESS FIRE" in vdc_text(v, 19), repr(vdc_text(v, 19).strip()))
        check("VDC title: a friend can join any time", "JOIN ANY TIME" in vdc_text(v, 21))
        v.vic_png(os.path.join(B, "shot", "join-title-vic.png"))
        v.mon('screenshot "%s" 2' % os.path.join(B, "shot", "join-title-vdc.png"), timeout=1)

        print("J2: Green first, Tan 6 s later")
        press(v, p1=FIRE)
        check("FIRE on port 1: join screen", v.b("g_state") == ST["JOIN"])
        v.frames(10)
        check("join screen: GREEN ARMY IS READY!", on_vic(v, "GREEN ARMY IS READY!"))
        check("join screen: Tan is told to press FIRE on port 2",
              on_vic(v, "TAN ARMY: PRESS FIRE") and on_vic(v, "PORT 2"))
        check("join screen: 1 player can press FIRE again", on_vic(v, "PRESS FIRE AGAIN"))
        check("join screen on the VDC too", "TAN ARMY: PRESS FIRE" in vdc_text(v, 11))
        v.vic_png(os.path.join(B, "shot", "join-wait-vic.png"))
        v.frames(360)                            # a person walks to the other joystick
        check("still waiting for Tan after 6 s (v1.0 gave up after 3 s)", v.b("g_state") == ST["JOIN"])
        press(v, p2=FIRE)
        v.wait_state("INTRO", 10)
        check("Tan's FIRE: 2 players", v.peek("human", 2) == [1, 1])
        v.warp(True)
        wait_aim(v, 0)
        v.warp(False)
        a0 = v.b("aim_ang")
        press(v, p1=UP, frames=1)
        check("Green's joystick aims Green's gun", v.b("aim_ang") == (a0 + 1 if a0 < 90 else 90))
        check("Tan's screen says HOLD FIRE, not JOIN", "HOLD FIRE" in vic_text(v)[0] and "JOIN" not in vic_text(v)[0],
              repr(vic_text(v)[0]))
        v.poke("t_freeze", 0xA5)
        v.held()
        a, c = miss_shot(v, 0)
        v.release()
        fire_side(v, 0, a, c)
        wait_aim(v, 1)
        a1 = v.b("aim_ang+1")
        press(v, p2=UP, frames=1)
        check("Tan's joystick aims Tan's gun", v.b("aim_ang+1") == (a1 + 1 if a1 < 90 else 90))
        check("Tan's screen: SHOT 01/10 FIRE", "SHOT" in vic_text(v)[0], repr(vic_text(v)[0]))
        v.poke("t_freeze", 0xA5)
        v.held()
        a, c = miss_shot(v, 1)
        v.release()
        fire_side(v, 1, a, c)
        check("Tan fired", v.peek("shots", 2) == [1, 1], str(v.peek("shots", 2)))

        print("J3: Tan first, Green 8 s later")
        to_title(v)
        press(v, p2=FIRE)
        v.frames(10)
        check("join screen: Green is told to press FIRE on port 1",
              on_vic(v, "GREEN ARMY: PRESS FIRE") and on_vic(v, "PORT 1"))
        v.frames(480)
        check("still waiting after 8 s", v.b("g_state") == ST["JOIN"])
        press(v, p1=FIRE)
        v.wait_state("INTRO", 10)
        check("Green's FIRE: 2 players", v.peek("human", 2) == [1, 1])

        print("J4: FIRE twice on one joystick = 1 player now")
        to_title(v)
        press(v, p1=FIRE)
        v.frames(60)
        f0 = v.w("frame")
        press(v, p1=FIRE)
        v.wait_state("INTRO", 10)
        check("second FIRE starts at once", (v.w("frame") - f0) % 65536 < 30)
        check("Green human, Tan computer", v.peek("human", 2) == [1, 0])
        v.warp(True)
        wait_aim(v, 0)
        v.warp(False)
        v.frames(5)
        check("the computer's screen says PRESS FIRE: JOIN", "PRESS FIRE: JOIN" in vic_text(v)[0], repr(vic_text(v)[0]))
        v.vic_png(os.path.join(B, "shot", "join-cpu-vic.png"))

        print("J5: late join on the computer's joystick")
        press(v, p2=FIRE)
        check("FIRE on port 2: Tan asks to join", v.peek("joinreq", 2) == [0, 1])
        check("... and Green's turn goes on", v.b("g_state") == ST["AIM"] and v.b("side") == 0 and v.peek("human", 2) == [1, 0])
        v.poke("t_freeze", 0xA5)
        v.held()
        a, c = miss_shot(v, 0)
        v.release()
        v.pokes([("aim_ang", [a]), ("aim_chg", [c])])
        v.inject(p1=FIRE)
        v.wait_state("FLIGHT", 60)
        v.inject()
        seen = []
        v.wait(lambda: (on_vic(v, "TAN ARMY JOINS THE BATTLE!") and seen.append(1)) or
               (v.b("g_state") == ST["AIM"] and v.b("side") == 1), timeout=120, poll=0.02, what="join message")
        check("Tan's next turn: TAN ARMY JOINS THE BATTLE!", bool(seen))
        wait_aim(v, 1)
        check("Tan is human now", v.peek("human", 2) == [1, 1])
        a1 = v.b("aim_ang+1")
        press(v, p2=UP, frames=1)
        check("Tan's joystick aims the gun", v.b("aim_ang+1") == (a1 + 1 if a1 < 90 else 90))
        v.frames(120)
        check("the computer does not fire for Tan", v.b("g_state") == ST["AIM"] and v.b("side") == 1)
        v.poke("t_freeze", 0xA5)
        v.held()
        a, c = miss_shot(v, 1)
        v.release()
        fire_side(v, 1, a, c)
        check("Tan fires with its own FIRE", v.peek("shots", 2) == [1, 1], str(v.peek("shots", 2)))

        print("J6: both press FIRE on the title together")
        to_title(v)
        press(v, p1=FIRE, p2=FIRE)
        v.wait_state("INTRO", 10)
        check("same-frame FIRE on both: 2 players", v.peek("human", 2) == [1, 1])

        print("J7: nobody answers the join screen")
        to_title(v)
        press(v, p2=FIRE)
        f0 = v.w("frame")
        v.frames(60)
        check("countdown shown: THE COMPUTER JOINS IN", on_vic(v, "THE COMPUTER JOINS IN"))
        v.wait_state("INTRO", 30)
        n = (v.w("frame") - f0) % 65536
        check("10 s, then 1 player (Tan human, Green computer)", 570 <= n <= 700 and v.peek("human", 2) == [0, 1], "%d frames" % n)
        v.warp(True)
        for _ in range(4):                       # Tan (human) fires when it is Tan's turn; wait for the computer's shot
            v.wait(lambda: (v.b("g_state") == ST["FLIGHT"] and v.b("side") == 0) or
                   (v.b("g_state") == ST["AIM"] and v.b("side") == 1), timeout=300, what="computer shot or Tan's turn")
            if v.b("side") == 0:
                break
            v.poke("t_freeze", 0xA5)
            v.held()
            a, c = miss_shot(v, 1)
            v.release()
            fire_side(v, 1, a, c)
        v.frames(5)                              # lastshooter is set just after the state changes
        check("the computer aims and fires Green's gun", v.b("lastshooter") == 0 and v.peek("human", 2) == [0, 1],
              "lastshooter %d human %s state %d side %d" % (v.b("lastshooter"), v.peek("human", 2), v.b("g_state"), v.b("side")))
        v.wait(lambda: v.b("g_state") == ST["AIM"] and v.b("side") == 1, timeout=300, what="Tan's turn")
        check("... and the game goes on to Tan's turn, Tan still human", v.peek("human", 2) == [0, 1])
        v.warp(False)

        print("J8: attract")
        to_title(v)
        v.poke("idle+1", 7)
        v.wait(lambda: v.b("attract") == 1, timeout=60, what="attract")
        v.wait_state("AIM", 120)
        v.frames(5)
        check("attract HUD: DEMO: PRESS FIRE", "DEMO: PRESS FIRE" in vic_text(v)[0], repr(vic_text(v)[0]))
        press(v, p2=FIRE)
        check("FIRE in attract: title, nobody joined",
              v.b("g_state") == ST["TITLE"] and v.peek("joinreq", 2) == [0, 0] and v.peek("human", 2) == [0, 0])

    print("%d checks passed, %d failed" % (len(passes), len(fails)))
    for f in fails:
        print("FAIL:", f)
    print("PASS" if not fails else "FAILED")
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
