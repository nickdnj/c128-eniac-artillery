"""ftcompose.py - Python copy of the game's cell compositor (src/game/draw.s
compose) and screen readers, so tests can check that what is on BOTH screens
is exactly what the game state says."""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _consts():
    g = {}
    for line in open(os.path.join(ROOT, "build", "glyphs.inc")):
        m = re.match(r"(\w+) = (\d+)", line)
        if m:
            g[m.group(1)] = int(m.group(2))
    hw = {}
    for line in open(os.path.join(ROOT, "src", "hw", "c128.inc")):
        m = re.match(r"(COL_\w+)\s*=\s*(\d+)", line)
        if m:
            hw[m.group(1)] = int(m.group(2))
    c = {}
    for line in open(os.path.join(ROOT, "src", "game", "main.s")):
        m = re.match(r"(C_\w+|WL|TB_R0)\s*=\s*(\w+)", line)
        if m:
            v = m.group(2)
            c[m.group(1)] = hw[v] if v in hw else int(v)
    c.setdefault("TB_R0", 3)
    return g, c


G, C = _consts()
WL = C["WL"]


def snapshot(v):
    """everything compose needs, read while the game is frozen"""
    s = {}
    s["H"] = v.peek("H", 120)
    s["CT"] = v.peek("CT", 120)
    for name, base in (("OBJG", 0x8A00), ("OBJC", 0x9700), ("TRA", 0x7000), ("TRB", 0x7D00)):
        s[name] = v.peek(base, 25 * 128)
    for k in ("sh_mask", "sh_wc", "sh_row", "fx_n", "fx_g", "fx_c", "lastshooter", "wavep", "tb_vis", "tb_vc0",
              "tr_on", "tr_row", "tr_col", "tr_c0", "tr_c1"):
        s[k] = v.b(k)
    s["fx_wc"] = v.peek("fx_wc", 4)
    s["fx_row"] = v.peek("fx_row", 4)
    s["rgbi"] = v.peek("vic2rgbi", 16)
    return s


def compose(s, wc, row):
    if s["sh_mask"] and wc == s["sh_wc"] and row == s["sh_row"]:
        return G["G_SHELLQ"] | s["sh_mask"], C["C_SHELL"], False
    for i in range(s["fx_n"]):
        if s["fx_wc"][i] == wc and s["fx_row"][i] == row:
            return s["fx_g"], s["fx_c"], False
    off = row * 128 + wc
    if s["OBJG"][off]:
        return s["OBJG"][off], s["OBJC"][off], False
    ta, tb = s["TRA"][off], s["TRB"][off]
    if tb:
        col = C["C_TRAILB"]
        if ta and s["lastshooter"] == 0:
            col = C["C_TRAILA"]
        return G["G_QUAD"] | ta | tb, col, False
    if ta:
        return G["G_QUAD"] | ta, C["C_TRAILA"], False
    y0 = (24 - row) * 8
    if s["CT"][wc]:
        if y0 >= WL:
            return 0x20, C["C_HUD"], False
        if y0 == WL - 8:
            return G["G_WAVE1"] + ((wc + s["wavep"]) & 1), C["C_WATER"], True   # either wave frame
        return G["G_DEEP"], C["C_WATER"], False
    d = s["H"][wc] - y0
    if d <= 0:
        return 0x20, C["C_HUD"], False
    if d <= 8:
        return G["G_TOP1"] - 1 + d, C["C_GRASS"], False
    return G["G_EARTH"] + ((wc ^ row) & 1), C["C_EARTH"], False


def in_box(s, wc, row):
    """cells under the open firing table, or under a closed one that the
    game has not restored yet (table_restore works in spare frame time)"""
    if s.get("tr_on") and s["tr_c0"] <= wc < s["tr_c1"] and C["TB_R0"] <= row <= C["TB_R0"] + 11:
        if row > s["tr_row"] or (row == s["tr_row"] and wc >= s["tr_col"]):
            return True
    if not s["tb_vis"] or row < C["TB_R0"] or row > C["TB_R0"] + 11:
        return False
    if wc < 80:
        return bool(s["tb_vis"] & 1) and 0 <= wc - s["tb_vc0"] < 40
    return bool(s["tb_vis"] & 2)


def check_screens(v, rows=range(3, 25), label=""):
    """freeze, compare every playfield cell of both screens with compose.
    Returns a list of mismatch strings."""
    was = v.b("t_freeze")
    v.poke("t_freeze", 0xA5)
    v.held()                         # the game is in its freeze loop: nothing moves
    s = snapshot(v)
    vic, vcol = v.vic_rows()
    bad = []
    for row in rows:
        codes, attrs = v.vdc_row(row)
        for wc in range(120):
            if in_box(s, wc, row):
                continue
            g, c, either = compose(s, wc, row)
            if wc < 80:
                gg, cc = codes[wc], attrs[wc] & 15
                want_c = s["rgbi"][c]
            else:
                gg, cc = vic[row * 40 + wc - 80], vcol[row * 40 + wc - 80]
                want_c = c
            okg = gg == g or (either and gg in (G["G_WAVE1"], G["G_WAVE2"]))
            if not okg or cc != want_c:
                bad.append("%s row %d wc %d (%s): screen %d/%d want %d/%d" % (label, row, wc, "VDC" if wc < 80 else "VIC", gg, cc, g, want_c))
    v.poke("t_freeze", was)
    return bad
