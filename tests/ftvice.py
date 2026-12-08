"""ftvice.py - drive x128 (VICE) running the shipped FIRING TABLE disk over
the remote monitor. Peek/poke by label (build/firing-table.lbl), wait for
game states, read VDC rows back through the t_vrow hook, render the VIC
screen from memory, and take exit screenshots of both screens.

The binary under test is the release PRG: test hooks are RAM bytes that do
nothing unless poked (input injection needs inj_magic = $A5)."""
import os
import re
import socket
import struct
import subprocess
import time
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
B = os.path.join(ROOT, "build")
DISK = os.path.join(B, "firing-table.d64")
LBL = os.path.join(B, "firing-table.lbl")

ST = dict(TITLE=1, JOIN=2, INTRO=3, AIM=4, FLIGHT=5, IMPACT=6, ROUND=7, MATCH=8, HIST=9, SWEEP=10)
UP, DOWN, LEFT, RIGHT, FIRE = 1, 2, 4, 8, 16

# VIC palette (VICE default-ish), RGBI palette
VICPAL = [(0, 0, 0), (255, 255, 255), (136, 57, 50), (103, 182, 189), (139, 63, 150), (85, 160, 73),
          (64, 49, 141), (191, 206, 114), (139, 84, 41), (87, 66, 0), (184, 105, 98), (80, 80, 80),
          (120, 120, 120), (148, 224, 137), (120, 105, 196), (159, 159, 159)]


def labels():
    d = {}
    for line in open(LBL):
        p = line.split()
        if len(p) == 3:
            d[p[2].lstrip(".")] = int(p[1], 16)
    return d


def write_png(path, w, h, rgb):
    raw = b"".join(b"\x00" + bytes(rgb[y * w * 3:(y + 1) * w * 3]) for y in range(h))
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


class Vice:
    def __init__(self, out=None, extra=None, warp=True):
        self.L = labels()
        self.port = 6600 + (os.getpid() % 300)
        self.out = out
        args = ["x128", "-default", "-ntsc", "-minimized", "+sound", "-sounddev", "dummy",
                "-drive8type", "1571", "-8", DISK, "-keybuf", 'dload"firing table",u8\nrun\n',
                "-remotemonitor", "-remotemonitoraddress", "ip4://127.0.0.1:%d" % self.port]
        if warp:
            args.append("-warp")
        if out:
            os.makedirs(os.path.dirname(out), exist_ok=True)
            for suf in ("-vdc.png", "-vic.png"):
                if os.path.exists(out + suf):
                    os.remove(out + suf)
            args += ["-exitscreenshot", out + "-vdc.png", "-exitscreenshotvicii", out + "-vic.png"]
        args += extra or []
        env = dict(os.environ, PATH="/opt/homebrew/bin:" + os.environ["PATH"])
        self.p = subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env)
        self.s = None
        for _ in range(80):
            try:
                self.s = socket.create_connection(("127.0.0.1", self.port), timeout=10)
                break
            except OSError:
                time.sleep(0.25)
        if not self.s:
            raise RuntimeError("no VICE monitor")

    def a(self, sym):
        if isinstance(sym, int):
            return sym
        m = re.match(r"([$\w]+)(?:\+(\d+))?$", sym)
        base, off = m.group(1), int(m.group(2) or 0)
        return (int(base[1:], 16) if base.startswith("$") else self.L[base]) + off

    def mon(self, cmd, until=None, timeout=3.0):
        s = self.s
        s.settimeout(0.005)
        try:
            while s.recv(65536):
                pass
        except (socket.timeout, BlockingIOError):
            pass
        for c in cmd.split(";"):
            s.sendall((c.strip() + "\n").encode())
        d = b""
        s.settimeout(0.05)
        t0 = time.time()
        pat = re.compile(until, re.I | re.S) if until else None
        while time.time() - t0 < timeout:
            try:
                c = s.recv(65536)
                if not c:
                    break
                d += c
            except socket.timeout:
                if pat is None and d:
                    break
            if pat and pat.search(d.decode(errors="replace")):
                break
        s.sendall(b"x\n")
        s.settimeout(0.02)
        try:
            s.recv(65536)
        except socket.timeout:
            pass
        return d.decode(errors="replace")

    def peek(self, sym, n=1):
        a0 = self.a(sym) if isinstance(sym, str) else sym
        out = []
        a = a0
        while len(out) < n:
            k = min(n - len(out), 256)
            for attempt in range(5):
                last = a + k - 1
                d = self.mon("m %04x %04x" % (a, last), until=r">C:%04x[^\n]*\n" % (a + ((k - 1) // 16) * 16))
                vals = {}
                for m in re.finditer(r">C:([0-9a-f]{4})((?:\s+[0-9a-f]{2}){1,16})", d, re.I):
                    base = int(m.group(1), 16)
                    for i, bb in enumerate(m.group(2).split()):
                        vals[base + i] = int(bb, 16)
                if all((a + i) in vals for i in range(k)):
                    break
                time.sleep(0.05)
            else:
                raise RuntimeError("peek failed at %04x" % a)
            out += [vals[a + i] for i in range(k)]
            a += k
        return out

    def b(self, sym):
        return self.peek(sym, 1)[0]

    def w(self, sym):
        v = self.peek(sym, 2)
        return v[0] | v[1] << 8

    def poke(self, sym, *vals):
        a = self.a(sym) if isinstance(sym, str) else sym
        self.mon("> %04x %s" % (a, " ".join("%02x" % (v & 0xFF) for v in vals)), timeout=0.3)

    def pokes(self, items):
        """several pokes in one monitor stop: [(sym, [vals]), ...]"""
        cmds = ["> %04x %s" % (self.a(s), " ".join("%02x" % (v & 0xFF) for v in vs)) for s, vs in items]
        self.mon(";".join(cmds), timeout=0.3)

    def wait(self, fn, timeout=300, poll=0.05, what="condition"):
        t0 = time.time()
        while time.time() - t0 < timeout:
            try:
                r = fn()
            except Exception:
                r = None
            if r:
                return r
            time.sleep(poll)
        raise TimeoutError("timeout waiting for %s" % what)

    def wait_state(self, st, timeout=300):
        want = ST[st] if isinstance(st, str) else st
        return self.wait(lambda: self.b("g_state") == want, timeout, what="state %s" % st)

    def wait_running(self, timeout=120):
        """program started: g_state is a valid state and frame moves"""
        def ok():
            f1 = self.w("frame")
            st = self.b("g_state")
            time.sleep(0.05)
            return 1 <= st <= 10 and self.w("frame") != f1
        return self.wait(ok, timeout, what="program running")

    def inject(self, p1=0, p2=0, keys=0):
        self.pokes([("inj1", [p1]), ("inj2", [p2]), ("inj_keys", [keys]), ("inj_magic", [0xA5])])

    def warp(self, on):
        """real speed (60 frames/s) for frame-precise input; warp otherwise"""
        self.mon("warp on" if on else "warp off")

    def held(self, timeout=60):
        """wait until the game is actually holding in its freeze loop"""
        self.wait(lambda: self.b("t_held") == 0xA5, timeout=timeout, poll=0.02, what="game held")

    def hold_at(self, state, timeout=300):
        """with t_stop set: wait for the game to hold itself in STATE"""
        self.wait(lambda: self.b("t_held") == 0xA5 and self.b("g_state") == ST[state], timeout=timeout,
                  poll=0.02, what="hold in %s" % state)

    def release(self):
        """let a held game run on, and wait until it has"""
        self.poke("t_freeze", 0)
        self.wait(lambda: self.b("t_held") == 0, timeout=60, poll=0.02, what="game running")

    def uninject(self):
        self.pokes([("inj1", [0]), ("inj2", [0]), ("inj_keys", [0]), ("inj_magic", [0])])

    def frames(self, n):
        f0 = self.w("frame")
        self.wait(lambda: (self.w("frame") - f0) % 65536 >= n, timeout=60 + n / 30, poll=0.02, what="%d frames" % n)

    def vdc_row(self, row):
        self.poke("t_vrow", row + 1)
        self.wait(lambda: self.b("t_vrow") == 0, timeout=20, poll=0.02, what="vdc row")
        v = self.peek("vrbuf", 160)
        return v[:80], v[80:]

    def vic_rows(self):
        scr = self.peek(0xC000, 1000)
        col = [c & 15 for c in self.peek(0xD800, 1000)]
        return scr, col

    def vic_png(self, path):
        cs = self.peek(0xC800, 2048)
        scr, col = self.vic_rows()
        bg = self.b(0xD021) & 15
        w, h = 320, 200
        rgb = bytearray(w * h * 3)
        for r in range(25):
            for c in range(40):
                ch, fg = scr[r * 40 + c], col[r * 40 + c]
                for y in range(8):
                    bits = cs[ch * 8 + y]
                    for x in range(8):
                        p = VICPAL[fg] if bits & (0x80 >> x) else VICPAL[bg]
                        i = ((r * 8 + y) * w + c * 8 + x) * 3
                        rgb[i:i + 3] = bytes(p)
        write_png(path, w, h, rgb)

    def quit(self):
        try:
            self.s.sendall(b"quit\n")
            self.p.wait(timeout=30)
        except Exception:
            pass
        finally:
            if self.p.poll() is None:
                self.p.kill()

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.quit()
