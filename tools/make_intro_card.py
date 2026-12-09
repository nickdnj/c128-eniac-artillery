#!/usr/bin/env python3
"""make_intro_card.py - the museum intro card for FIRING TABLE, as a printable
PDF: one US Letter page (portrait, 0.4 in margins). What the game is, how to
start it on the Commodore 128, the ENIAC story, controls, a QR code to the
project, and a small line for volunteers.

Needs reportlab, qrcode and pillow (build/venv, see README).
Usage: make_intro_card.py OUT.pdf LEFT_VDC_4x3.png RIGHT_VIC_4x3.png
"""
import sys

import qrcode
from PIL import Image
from reportlab.lib.colors import Color, white, black
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.utils import ImageReader
from reportlab.pdfgen import canvas
from reportlab.platypus import Paragraph

OUT, LEFT, RIGHT = sys.argv[1:4]
URL = "https://github.com/nickdnj/c128-eniac-artillery"
COMMAND = 'DLOAD "FIRING TABLE",U8'

W, H = 612, 792
M = 29
OLIVE = Color(0.20, 0.24, 0.12)
KHAKI = Color(0.86, 0.80, 0.55)
GREEN = Color(0.45, 0.85, 0.35)
SCREEN_BG = Color(0.17, 0.13, 0.55)
SCREEN_FG = Color(0.62, 0.62, 1.0)
YELLOW = Color(1.0, 0.85, 0.0)
GREY = Color(0.35, 0.35, 0.35)

c = canvas.Canvas(OUT, pagesize=(W, H))
c.setTitle("FIRING TABLE - an ENIAC artillery duel for the Commodore 128 - intro card")
c.setAuthor("FIRING TABLE project")

# ---------------------------------------------------------------- header
bh = 84
top = H - M
c.setFillColor(OLIVE)
c.roundRect(M, top - bh, W - 2 * M, bh, 8, stroke=0, fill=1)
c.setFillColor(KHAKI)
c.setFont("Helvetica-Bold", 44)
c.drawString(M + 16, top - 50, "FIRING TABLE")
c.setFillColor(GREEN)
c.setFont("Helvetica-Bold", 17)
c.drawString(M + 18, top - 74, "An ENIAC artillery duel for the Commodore 128")
# a little shell arc
c.setStrokeColor(KHAKI)
c.setLineWidth(1.6)
c.setDash(2, 3)
p = c.beginPath()
ax, ay = W - M - 150, top - 70
p.moveTo(ax, ay)
p.curveTo(ax + 40, ay + 70, ax + 90, ay + 70, ax + 128, ay + 4)
c.drawPath(p, stroke=1, fill=0)
c.setDash()
c.setFillColor(white)
c.circle(ax + 128, ay + 4, 3.5, stroke=0, fill=1)

# ---------------------------------------------------------------- how to start
y = top - bh - 10
ph = 176
c.setFillColor(SCREEN_BG)
c.roundRect(M, y - ph, W - 2 * M, ph, 8, stroke=0, fill=1)
c.setStrokeColor(SCREEN_FG)
c.setLineWidth(2)
c.roundRect(M + 4, y - ph + 4, W - 2 * M - 8, ph - 8, 6, stroke=1, fill=0)
c.setFillColor(YELLOW)
c.setFont("Helvetica-Bold", 17)
c.drawString(M + 18, y - 27, "HOW TO START IT ON THIS COMMODORE 128")
c.setFillColor(white)
c.setFont("Helvetica-Bold", 14)
c.drawString(M + 18, y - 50, "1.  Put the FIRING TABLE disk in the disk drive.")
c.drawString(M + 18, y - 72, "2.  Type this exactly (U8 means disk drive 8), then press RETURN:")
c.setFillColor(black)
c.roundRect(M + 44, y - 116, W - 2 * M - 88, 36, 5, stroke=0, fill=1)
c.setFillColor(SCREEN_FG)
c.setFont("Courier-Bold", 26)
c.drawCentredString(W / 2, y - 106, COMMAND)
c.setFillColor(white)
c.setFont("Helvetica-Bold", 14)
c.drawString(M + 18, y - 138, "3.  When it says READY, type RUN and press RETURN.")
c.setFillColor(YELLOW)
c.drawString(M + 18, y - 161, "4.  1 PLAYER: press FIRE.     2 PLAYERS: BOTH joysticks press FIRE.")
y -= ph + 12

# ---------------------------------------------------------------- the two screens
sh = 118
shots = [(LEFT, "LEFT SCREEN", "80 columns: the Green army"),
         (RIGHT, "RIGHT SCREEN", "40 columns: the Tan army")]
imgs = [Image.open(p).convert("RGB") for p, _, _ in shots]
widths = [im.width * sh / im.height for im in imgs]
gap = (W - 2 * M - sum(widths)) / 3
x = M + gap
for (path, name, sub), im, w in zip(shots, imgs, widths):
    c.drawImage(ImageReader(im), x, y - sh, w, sh)
    c.setStrokeColor(OLIVE)
    c.setLineWidth(1.5)
    c.rect(x, y - sh, w, sh, stroke=1, fill=0)
    c.setFillColor(OLIVE)
    c.setFont("Helvetica-Bold", 10)
    c.drawString(x, y - sh - 13, name)
    c.setFillColor(GREY)
    c.setFont("Helvetica", 9)
    c.drawString(x + c.stringWidth(name, "Helvetica-Bold", 10) + 6, y - sh - 13, sub)
    x += w + gap
c.setFillColor(GREY)
c.setFont("Helvetica-Oblique", 8.5)
c.drawCentredString(W / 2, y - sh - 27, "A Green shell crossing from one monitor to the other (VICE emulator screenshots).")
y -= sh + 40

# ---------------------------------------------------------------- text columns
H1 = ParagraphStyle("h", fontName="Helvetica-Bold", fontSize=12, leading=14, textColor=OLIVE, spaceAfter=3)
B = ParagraphStyle("b", fontName="Helvetica", fontSize=9.6, leading=12.2, spaceAfter=4)
LI = ParagraphStyle("li", parent=B, leftIndent=11, bulletIndent=0, spaceAfter=2.5)
colw = (W - 2 * M - 22) / 2


def block(items, x0, y0, width):
    for p in items:
        w, h = p.wrap(width, 1000)
        y0 -= h
        p.drawOn(c, x0, y0)
        y0 -= p.getSpaceAfter() if hasattr(p, "getSpaceAfter") else 0
    return y0


left = [
    Paragraph("THE GAME", H1),
    Paragraph("Two armies, one on each monitor, take turns firing at each other's gun or ship. "
              "Each turn you set the gun's <b>elevation</b> and the <b>powder charge</b>. The wind, "
              "the air temperature and the altitude change every round, and they bend the shell's path. "
              "First to <b>3 hits</b> wins. Four battlefields: land against land, sea against sea, "
              "land against sea and sea against land.", B),
    Paragraph("&nbsp;", ParagraphStyle("sp", parent=B, fontSize=4, leading=4)),
    Paragraph("WHY ENIAC?", H1),
    Paragraph("ENIAC, unveiled in 1946, was built for the US Army to compute <b>firing tables</b>: "
              "books telling gunners what elevation to use for a given range, wind and air. Each "
              "trajectory was worked out in small time steps, a sum per step. By hand that took many hours; "
              "ENIAC did it faster than the shell itself flies.", B),
    Paragraph("This game does the same, in miniature. Before every shot the Commodore 128 computes "
              "a firing table for today's conditions, step by step, and shows it on your screen. "
              "Read it, pick your angle, fire.", B),
]
right = [
    Paragraph("CONTROLS", H1),
    Paragraph("<b>Green army</b>: left monitor, joystick in <b>port 1</b>. <b>Tan army</b>: right monitor, "
              "joystick in <b>port 2</b>.", LI.clone("c0", bulletText="•")),
    Paragraph("<b>Up / down</b>: elevation, 0 to 90 degrees.", LI.clone("c1", bulletText="•")),
    Paragraph("<b>Left / right</b>: powder charge, 20 to 99.", LI.clone("c2", bulletText="•")),
    Paragraph("<b>FIRE</b>: fire the gun.", LI.clone("c3", bulletText="•")),
    Paragraph("<b>Playing the computer?</b> A friend can join any time: press FIRE on the computer's "
              "joystick, and that army is yours from its next turn.", LI.clone("c4", bulletText="•")),
]
xl, xr = M + 4, M + 4 + colw + 22
y_left = block(left, xl, y, colw)
y_right = block(right, xr, y, colw)

# ---------------------------------------------------------------- QR code
qr = qrcode.QRCode(error_correction=qrcode.constants.ERROR_CORRECT_M, border=0, box_size=1)
qr.add_data(URL)
qr.make(fit=True)
mat = qr.get_matrix()
n = len(mat)
qsize = 96
cell = qsize / n
pad = 4 * cell
qx = xr + pad
qy = y_right - 10 - pad - qsize
c.setFillColor(white)
c.rect(qx - pad, qy - pad, qsize + 2 * pad, qsize + 2 * pad, stroke=0, fill=1)
c.setFillColor(black)
for r, row in enumerate(mat):
    for k, on in enumerate(row):
        if on:
            c.rect(qx + k * cell, qy + qsize - (r + 1) * cell, cell + 0.2, cell + 0.2, stroke=0, fill=1)
c.setStrokeColor(OLIVE)
c.setLineWidth(1.5)
c.rect(qx - pad - 1.5, qy - pad - 1.5, qsize + 2 * pad + 3, qsize + 2 * pad + 3, stroke=1, fill=0)
tx = qx + qsize + pad + 14
tw = xr + colw - tx
cap = [
    Paragraph("HOW IT WAS MADE", ParagraphStyle("g", fontName="Helvetica-Bold", fontSize=11, leading=13, textColor=OLIVE)),
    Paragraph("Written in 6502 assembly language for the C128, which can drive two monitors at once. "
              "Designed, coded and tested with an AI assistant (Claude, by Anthropic). "
              "Scan for the source code.", ParagraphStyle("gc", parent=B, fontSize=8.6, leading=10.6, spaceBefore=3)),
]
block(cap, tx, qy + qsize + pad - 2, tw)

# ---------------------------------------------------------------- footer
c.setStrokeColor(GREY)
c.setLineWidth(0.6)
c.line(M, M + 30, W - M, M + 30)
foot = Paragraph(
    "<b>Volunteers:</b> hold CTRL + C= + F1 for half a second to go back to the title; CTRL + C= + F7 for a full reset. "
    "An original, non-commercial game made for the Vintage Computer Federation museum. Not for sale.",
    ParagraphStyle("f", fontName="Helvetica", fontSize=7.6, leading=9.4, textColor=GREY))
w, h = foot.wrap(W - 2 * M, 100)
foot.drawOn(c, M, M + 24 - h)

c.showPage()
c.save()
low = min(y_left, qy - pad)
print("wrote %s; text ends at y=%.0f, footer rule at y=%d (gap %.0f pt)" % (OUT, low, M + 30, low - (M + 30)))
