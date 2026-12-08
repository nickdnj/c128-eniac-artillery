#!/usr/bin/env python3
"""vice_cost.py [MODE] - cycle cost of single routines of the SHIPPED game.

The game is held in its freeze loop at a turn start (t_stop), then each
routine is run once through a JSR/BRK trampoline at $A400 with the VICE
monitor's stopwatch, and the CPU registers are put back. Prints cycles per
call (one NTSC frame = 17095). A measuring tool, not a pass/fail test.
"""
import os
import re
import socket
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ftvice import Vice, FIRE

MODE = int(sys.argv[1]) if len(sys.argv) > 1 else 0
TRAMP = 0xA400


def raw(v, cmd, until, timeout=10):
    """send monitor commands without leaving the monitor; read until regex"""
    s = v.s
    for c in cmd.split(";"):
        s.sendall((c.strip() + "\n").encode())
    d = b""
    s.settimeout(0.05)
    t0 = time.time()
    while time.time() - t0 < timeout:
        try:
            c = s.recv(65536)
            if c:
                d += c
        except socket.timeout:
            pass
        if re.search(until, d.decode(errors="replace"), re.I | re.S):
            break
    return d.decode(errors="replace")


def enter(v):
    """stop the CPU in the monitor (any command does) and drain"""
    s = v.s
    s.settimeout(0.01)
    try:
        while s.recv(65536):
            pass
    except (socket.timeout, BlockingIOError):
        pass
    return raw(v, "r", r"\(C:\$[0-9a-f]{4}\)\s*$")


def cost(v, sym, a=0, x=0, y=0):
    addr = v.a(sym)
    v.pokes([(TRAMP, [0x20, addr & 0xFF, addr >> 8, 0x00])])     # jsr sym ; brk
    regs = enter(v)
    m = re.search(r"\.;([0-9a-f]{4}) ([0-9a-f]{2}) ([0-9a-f]{2}) ([0-9a-f]{2}) ([0-9a-f]{2})", regs, re.I)
    pc, ra, rx, ry, sp = m.groups()
    raw(v, "break %04x" % (TRAMP + 3), r"BREAK:")
    raw(v, "r pc = $%04x, a = $%02x, x = $%02x, y = $%02x" % (TRAMP, a, x, y), r"\(C:")
    raw(v, "sw reset", r"\(C:")
    out = raw(v, "x", r"\(C:\$%04x\)" % (TRAMP + 3), timeout=20)
    sw = raw(v, "sw", r"\(C:\$[0-9a-f]{4}\)\s*$")
    cyc = [int(n) for n in re.findall(r"Stopwatch:\s+(\d+)", sw)]
    raw(v, "del", r"\(C:")
    raw(v, "r pc = $%s, a = $%s, x = $%s, y = $%s, sp = $%s" % (pc, ra, rx, ry, sp), r"\(C:")
    v.s.sendall(b"x\n")
    time.sleep(0.05)
    return cyc[-1] if cyc else None, sw


def main():
    with Vice() as v:
        v.wait_running()
        v.wait_state("TITLE")
        v.pokes([("t_mode", [MODE]), ("t_seed", [0x12, 0x34])])
        v.inject(p1=FIRE)
        v.frames(3)
        v.inject()
        v.poke("t_stop", 1)
        v.hold_at("AIM", 120)
        v.wait(lambda: True)
        side = v.b("side")
        # let the table finish while held? no: measure from the held turn start
        tests = [
            ("hud_side", dict(x=side)),
            ("hud_all", {}),
            ("update_barrel", dict(x=side)),
            ("table_start", dict(x=side, a=60)),
            ("men_tick", {}),
            ("wave_tick", {}),
            ("inp_read", {}),
            ("snd_tick", {}),
            ("phys_step", {}),
            ("table_close", {}),
            ("msg_clear", {}),
        ]
        for name, regs in tests:
            c, sw = cost(v, name, **regs)
            print("%-16s %7s cycles" % (name, c))
            sys.stdout.flush()
        # box steps: one blank row, the title step, the target/last-shot step
        for label, fr in (("box row", v.a("TB_R0") if False else 3), ("box title", 15), ("box target", 16)):
            v.poke("tb_fr", fr)
            c, sw = cost(v, "tf_step")
            print("%-16s %7s cycles" % (label, c))
        # one table row printed
        v.pokes([("tb_fr", [0]), ("tb_shown", [0]), ("tb_done", [1])])
        c, sw = cost(v, "table_rows")
        print("%-16s %7s cycles" % ("table row", c))
        # one charge step (apply_dir RIGHT)
        c, sw = cost(v, "apply_dir", a=8, x=side)
        print("%-16s %7s cycles" % ("charge step", c))
        c, sw = cost(v, "apply_dir", a=1, x=side)
        print("%-16s %7s cycles" % ("angle step", c))


if __name__ == "__main__":
    sys.exit(main())
