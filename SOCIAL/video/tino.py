#!/usr/bin/env python3
"""Studi di stile di Tino Alverde: stesso personaggio, quattro trattamenti grafici.

Uso: python3 SOCIAL/video/tino.py  ->  SOCIAL/clip-social/tino/stile-{A..D}.png e confronto.png
"""
import math, random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageChops, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "clip-social" / "tino"
FONT = str(ROOT / "landing" / "fonts" / "SpaceGrotesk-Bold.ttf")
W, H, S = 1080, 1920, 2

BASE = dict(wall=(233, 222, 190), panel=(172, 188, 168), floor=(150, 98, 62), wood=(178, 112, 62),
            skin=(238, 186, 146), hair=(78, 44, 30), top=(206, 88, 46), pants=(46, 74, 104),
            white=(252, 246, 232), ink=(30, 20, 18), note=(150, 190, 120), pig=(226, 128, 124),
            metal=(72, 110, 108), sky=(96, 150, 178), plant=(70, 122, 78), accent=(240, 182, 44))

STYLES = {
    "AB": dict(name="MISTO: B CON LE LUCI DI A", line=6, shadow=.70, hatch=9, rim=True, grad=False, drop=False, dots=False,
               pal=dict(wall=(208, 170, 128), panel=(100, 124, 118), floor=(116, 72, 50), sky=(40, 56, 100))),
    "A": dict(name="CINEMA", line=4, shadow=.62, hatch=0, rim=True, grad=True, drop=False, dots=False,
              pal=dict(wall=(196, 150, 112), panel=(74, 96, 100), floor=(104, 62, 46), sky=(34, 48, 92))),
    "B": dict(name="INCISIONE", line=8, shadow=.82, hatch=9, rim=False, grad=False, drop=False, dots=False, pal={}),
    "C": dict(name="CARTA RITAGLIATA", line=0, shadow=.90, hatch=0, rim=False, grad=False, drop=True, dots=False,
              pal=dict(wall=(244, 196, 150), panel=(232, 150, 112), floor=(120, 84, 92), top=(52, 138, 128),
                       pants=(70, 58, 96))),
    "D": dict(name="FUMETTO POP", line=10, shadow=.72, hatch=0, rim=False, grad=False, drop=False, dots=True,
              pal=dict(wall=(255, 214, 54), panel=(64, 150, 224), floor=(214, 70, 60), top=(230, 50, 60),
                       pants=(36, 60, 150), skin=(255, 198, 160), sky=(150, 220, 250))),
}


def oval(cx, cy, rx, ry, rot=0.0, n=72):
    c, s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        x, y = rx * math.cos(a), ry * math.sin(a)
        pts.append((cx + x * c - y * s, cy + x * s + y * c))
    return pts


def smooth(ctrl, closed=True, n=14):
    """Catmull-Rom: curve morbide dai punti di controllo."""
    p = ctrl[:]
    p = [p[-1]] + p + p[:2] if closed else [p[0]] + p + [p[-1]]
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1:i + 3]
        for k in range(n):
            t = k / n
            out.append(tuple(.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t * t
                                   + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t ** 3) for j in (0, 1)))
    if not closed:
        out.append(p[-2])
    return out


def box(x0, y0, x1, y1, r=16):
    pts = []
    for cx, cy, a0 in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        pts += [(cx + r * math.cos(math.radians(a0 + i * 15)), cy + r * math.sin(math.radians(a0 + i * 15)))
                for i in range(7)]
    return pts


def mix(a, b, k):
    return tuple(int(x + (y - x) * k) for x, y in zip(a, b))


class Canvas:
    def __init__(self, st):
        self.st = st
        self.c = {**BASE, **st["pal"]}
        self.tf = lambda x, y: (x, y)
        self.im = Image.new("RGBA", (W * S, H * S), self.c["wall"] + (255,))

    def paste(self, color, mask, at):
        layer = Image.new("RGBA", mask.size, color[:3] + (0,))
        layer.putalpha(mask if len(color) == 3 else mask.point(lambda v: v * color[3] // 255))
        self.im.alpha_composite(layer, at)

    def shape(self, pts, color, shade=26, line=None, flat=False):
        st = self.st
        pts = [(x * S, y * S) for x, y in (self.tf(*q) for q in pts)]
        pad = 60 * S
        x0 = max(int(min(p[0] for p in pts)) - pad, 0)
        y0 = max(int(min(p[1] for p in pts)) - pad, 0)
        x1 = min(int(max(p[0] for p in pts)) + pad, W * S)
        y1 = min(int(max(p[1] for p in pts)) + pad, H * S)
        if x1 <= x0 or y1 <= y0:
            return
        local = [(x - x0, y - y0) for x, y in pts]
        mask = Image.new("L", (x1 - x0, y1 - y0))
        ImageDraw.Draw(mask).polygon(local, fill=255)
        if st["drop"] and not flat:                                # ombra portata della carta
            sh = Image.new("L", mask.size)
            sh.paste(mask, (-9 * S, 13 * S))
            self.paste((40, 10, 30, 110), sh.filter(ImageFilter.GaussianBlur(8 * S)), (x0, y0))
        self.paste(color, mask, (x0, y0))
        if shade and not flat:                                     # lato opposto alla luce (in alto a destra)
            lit = Image.new("L", mask.size)
            lit.paste(mask, (shade * S, -int(shade * .7) * S))
            dark = ImageChops.subtract(mask, lit)
            if st["grad"]:
                dark = ImageChops.multiply(dark.filter(ImageFilter.GaussianBlur(5 * S)), mask)
            shadow = mix((0, 0, 0), color, st["shadow"])
            if st["dots"]:
                grid = Image.new("L", mask.size)
                gd = ImageDraw.Draw(grid)
                for j, gy in enumerate(range(0, mask.size[1], 9 * S)):
                    for gx in range((j % 2) * 5 * S, mask.size[0], 10 * S):
                        gd.ellipse([gx, gy, gx + 7 * S, gy + 7 * S], fill=255)
                self.paste(mix((0, 0, 0), color, .55), ImageChops.multiply(grid, dark), (x0, y0))
            else:
                self.paste(shadow, dark, (x0, y0))
            if st["hatch"]:
                lines = Image.new("L", mask.size)
                ld = ImageDraw.Draw(lines)
                h = mask.size[1]
                for k in range(-h, mask.size[0], st["hatch"] * S):
                    ld.line([(k, h), (k + h, 0)], fill=255, width=2 * S + 1)
                self.paste(mix((0, 0, 0), color, .42), ImageChops.multiply(lines, dark), (x0, y0))
            if st["rim"]:
                back = Image.new("L", mask.size)
                back.paste(mask, (-7 * S, 6 * S))
                self.paste((255, 214, 150, 190), ImageChops.subtract(mask, back), (x0, y0))
        width = st["line"] if line is None else (line if st["line"] else 0)
        if width:
            d = ImageDraw.Draw(self.im)
            d.line([(x, y) for x, y in pts + pts[:2]], fill=self.c["ink"], width=width * S, joint="curve")

    def stroke(self, pts, width, color=None):
        d = ImageDraw.Draw(self.im)
        pts = [(x * S, y * S) for x, y in (self.tf(*q) for q in pts)]
        color = color or self.c["ink"]
        d.line(pts, fill=color, width=width * S, joint="curve")
        for x, y in (pts[0], pts[-1]):
            r = width * S / 2
            d.ellipse([x - r, y - r, x + r, y + r], fill=color)

    def glow(self, cx, cy, r, color):
        mask = Image.new("L", (W // 4, H // 4))
        ImageDraw.Draw(mask).ellipse([(cx - r) / 4, (cy - r) / 4, (cx + r) / 4, (cy + r) / 4], fill=255)
        mask = mask.filter(ImageFilter.GaussianBlur(r / 9)).resize(self.im.size)
        self.paste(color, mask, (0, 0))


def room(k):
    c = k.c
    k.shape(box(-40, 1130, 1120, 1520, 4), c["panel"], 0)
    for x in range(30, 1080, 270):
        k.shape(box(x, 1185, x + 215, 1460), mix(c["panel"], c["white"], .12), 14, line=4)
    k.shape(box(-40, 1505, 1120, 1960, 4), c["floor"], 0)
    for i in range(-6, 13):
        k.stroke([(540 + i * 105, 1512), (540 + i * 290, 1930)], 4, mix(c["floor"], c["ink"], .5))
    # finestra
    k.shape(box(60, 180, 390, 640, 26), c["wood"], 18)
    k.shape(box(90, 210, 360, 610, 8), c["sky"], 0)
    k.shape(oval(290, 290, 36, 36), c["white"], 14, line=3)
    k.shape([(90, 610), (90, 520), (150, 520), (150, 470), (215, 470), (215, 545), (270, 545), (270, 500),
             (360, 500), (360, 610)], mix(c["sky"], c["ink"], .55), 0, line=3)
    k.stroke([(225, 210), (225, 610)], 12, c["wood"])
    k.stroke([(90, 405), (360, 405)], 12, c["wood"])
    scale = lambda ax, ay, f: (lambda x, y: (ax + (x - ax) * f, ay + (y - ay) * f))
    # calendario
    k.shape(box(880, 560, 1020, 735, 10), c["white"], 12)
    k.shape(box(880, 560, 1020, 608, 10), (190, 50, 44), 10)
    for x in (915, 985):
        k.shape(box(x - 7, 542, x + 7, 582, 7), c["metal"], 4, line=3)
    d = ImageDraw.Draw(k.im)
    d.text((950 * S, 672 * S), "1", font=ImageFont.truetype(FONT, 82 * S), fill=c["ink"], anchor="mm")
    k.tf = lambda x, y: (x + 70, y * .72)
    # lampada
    k.stroke([(700, -20), (700, 190)], 7)
    k.shape(smooth([(650, 190), (750, 190), (835, 300), (700, 318), (565, 300)]), c["metal"], 40)
    k.shape(oval(700, 318, 46, 26), (255, 226, 130), 0, line=4)
    k.tf = scale(960, 960, .82)
    # mensola con salvadanaio
    k.shape(box(820, 940, 1060, 975, 6), c["wood"], 10)
    for x in (855, 915, 975):
        k.shape(box(x, 900, x + 26, 945, 8), c["pig"], 6, line=4)
    k.shape(oval(935, 875, 92, 68), c["pig"], 28)
    k.shape([(975, 820), (1012, 790), (1010, 842)], c["pig"], 8)
    k.shape(oval(1022, 885, 28, 32), mix(c["pig"], c["white"], .2), 8, line=4)
    k.shape(oval(975, 855, 8, 9), c["ink"], 0, line=0)
    k.stroke([(900, 816), (945, 812)], 9)
    k.tf = lambda x, y: (x, y)
    # pianta
    for ang, ln in ((-38, 190), (-14, 260), (10, 230), (34, 170)):
        cx = 110 + math.sin(math.radians(ang)) * ln / 2
        cy = 1400 - math.cos(math.radians(ang)) * ln / 2
        k.shape(oval(cx, cy, 30, ln / 2, ang), c["plant"], 16, line=4)
    k.shape([(45, 1390), (175, 1390), (152, 1540), (68, 1540)], c["top"], 22)


def chair(k):
    c = k.c
    wood = c["wood"]
    for x in (236, 796):                                            # montanti
        k.shape(box(x, 660, x + 48, 1360, 20), wood, 20)
        k.shape(oval(x + 24, 648, 36, 36), wood, 16)
        k.shape(box(x - 4, 700, x + 52, 718, 8), mix(wood, c["ink"], .2), 6, line=3)
    for y in (720, 860, 1000):
        k.shape(smooth([(270, y + 6), (540, y - 14), (810, y + 6), (812, y + 66), (540, y + 50), (268, y + 66)]), wood, 18)
        k.stroke(smooth([(330, y + 30), (460, y + 20), (600, y + 24)], False), 3, mix(wood, c["ink"], .35))
    for x in (262, 768):                                            # gambe davanti
        k.shape(box(x, 1340, x + 50, 1745, 16), wood, 20)
    k.shape(box(285, 1590, 795, 1622, 12), mix(wood, c["ink"], .15), 10)
    k.shape(box(232, 1300, 848, 1372, 26), wood, 24)


def note(k, cx, cy, ang):
    c = k.c
    a = math.radians(ang)
    rot = lambda x, y: (cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a))
    rect = lambda w, h: [rot(-w, -h), rot(w, -h), rot(w, h), rot(-w, h)]
    k.shape(rect(52, 100), c["note"], 14)
    k.shape(rect(39, 86), mix(c["note"], c["white"], .45), 0, line=3)
    k.shape(oval(*rot(0, -36), 25, 25), c["note"], 6, line=3)
    tile = Image.new("RGBA", (120 * S, 60 * S))
    ImageDraw.Draw(tile).text((60 * S, 30 * S), "50", font=ImageFont.truetype(FONT, 34 * S),
                              fill=mix(c["note"], c["ink"], .55), anchor="mm")
    tile = tile.rotate(-ang, Image.BICUBIC, expand=True)
    x, y = rot(0, -36)
    k.im.alpha_composite(tile, (int(x * S - tile.width / 2), int(y * S - tile.height / 2)))


def legs(k):
    c = k.c
    jeans, ink = c["pants"], c["ink"]
    seam = mix(jeans, c["white"], .28)
    for s in (-1, 1):
        X = lambda dx: 540 + s * dx
        k.shape(smooth([(X(58), 1440), (X(178), 1440), (X(170), 1570), (X(158), 1690), (X(76), 1690), (X(66), 1570)]), jeans, 30)
        k.shape(box(min(X(70), X(166)), 1680, max(X(70), X(166)), 1712, 10), c["white"], 10, line=4)            # calzino
        k.shape(box(min(X(68), X(168)), 1655, max(X(68), X(168)), 1690, 10), mix(jeans, c["white"], .14), 10, line=4)  # risvolto
        k.stroke([(X(118), 1475), (X(116), 1650)], 3, seam)
        k.stroke(smooth([(X(80), 1600), (X(120), 1622), (X(152), 1606)], False), 4, mix(jeans, ink, .5))
        # scarpa: tomaia, punta, suola, lacci
        k.shape(smooth([(X(72), 1700), (X(166), 1700), (X(205), 1748), (X(212), 1782), (X(118), 1796), (X(34), 1780), (X(46), 1738)]), c["top"], 24)
        k.shape(smooth([(X(72), 1758), (X(130), 1744), (X(196), 1764), (X(118), 1784)]), c["white"], 12, line=4)
        k.shape(smooth([(X(36), 1772), (X(120), 1786), (X(210), 1774), (X(206), 1800), (X(120), 1812), (X(40), 1798)]), c["white"], 10, line=5)
        for y in (1712, 1728, 1744):
            k.stroke([(X(96), y), (X(146), y + 6)], 5, c["white"])
        # coscia vista di fronte, ginocchio in avanti
        k.shape(smooth([(X(20), 1290), (X(170), 1285), (X(196), 1400), (X(182), 1478), (X(115), 1495), (X(48), 1478), (X(28), 1390)]), jeans, 36)
        k.stroke(smooth([(X(66), 1440), (X(115), 1462), (X(168), 1438)], False), 4, mix(jeans, ink, .5))
        k.stroke(smooth([(X(160), 1310), (X(176), 1390), (X(166), 1450)], False), 3, seam)


def torso(k):
    c = k.c
    top, ink = c["top"], c["ink"]
    fold = mix(top, ink, .45)
    rib = mix(top, ink, .16)
    # cappuccio dietro al collo
    k.shape(smooth([(382, 850), (450, 770), (540, 800), (630, 770), (698, 850), (650, 905), (430, 905)]), mix(top, ink, .22), 22)
    k.shape(smooth([(490, 760), (590, 760), (594, 860), (540, 885), (486, 860)]), mix(c["skin"], ink, .12), 20)
    k.shape(smooth([(450, 845), (540, 868), (630, 845), (740, 885), (772, 975), (738, 1130), (748, 1300),
                    (540, 1325), (332, 1300), (342, 1130), (308, 975), (340, 885)]), top, 46)
    k.shape(smooth([(486, 858), (540, 872), (594, 858), (578, 912), (540, 945), (502, 912)]), c["white"], 12)   # maglietta
    for s in (-1, 1):
        k.shape(smooth([(540 + s * 50, 852), (540 + s * 92, 858), (540 + s * 52, 930), (540 + s * 6, 958), (540 + s * 30, 905)]),
                mix(top, c["white"], .08), 10, line=4)
    k.shape(smooth([(342, 1268), (540, 1290), (738, 1268), (746, 1320), (540, 1345), (334, 1320)]), rib, 14, line=5)
    for x in range(360, 740, 18):
        k.stroke([(x, 1292), (x, 1322)], 3, fold)
    k.shape(smooth([(440, 1150), (540, 1140), (640, 1150), (690, 1262), (540, 1272), (390, 1262)]), mix(top, ink, .07), 16, line=4)
    for s in (-1, 1):
        k.stroke(smooth([(540 + s * 108, 1165), (540 + s * 122, 1215), (540 + s * 142, 1245)], False), 7, fold)
        k.shape(oval(540 + s * 38, 930, 9, 9), c["metal"], 0, line=3)
        cord = smooth([(540 + s * 38, 934), (540 + s * 52, 1000), (540 + s * 40, 1062)], False)
        k.stroke(cord, 11)
        k.stroke(cord, 6, c["white"])
        k.shape(box(540 + s * 40 - 8, 1058, 540 + s * 40 + 8, 1092, 5), c["accent"], 4, line=3)
        k.stroke(smooth([(540 + s * 150, 900), (540 + s * 190, 985), (540 + s * 176, 1075)], False), 4, fold)   # cucitura
        k.stroke(smooth([(540 + s * 196, 1215), (540 + s * 150, 1228), (540 + s * 130, 1260)], False), 4, fold)


def arms(k):
    c = k.c
    top, ink, skin = c["top"], c["ink"], c["skin"]
    fold = mix(top, ink, .45)
    for s in (-1, 1):
        X = lambda dx: 540 + s * dx
        k.shape(smooth([(X(165), 882), (X(232), 915), (X(272), 1020), (X(292), 1125), (X(268), 1188), (X(205), 1200),
                        (X(130), 1160), (X(105), 1110), (X(130), 1075), (X(195), 1100), (X(196), 1040), (X(178), 965)]), top, 34)
        for pts in ([(X(262), 1105), (X(225), 1128), (X(200), 1122)], [(X(270), 1145), (X(235), 1160), (X(212), 1185)]):
            k.stroke(smooth(pts, False), 4, fold)
        k.shape(smooth([(X(108), 1092), (X(152), 1102), (X(138), 1162), (X(96), 1146)]), mix(top, ink, .16), 10, line=5)
        for j in range(4):
            k.stroke([(X(112 + j * 10), 1102), (X(102 + j * 10), 1145)], 3, fold)


def hands(k):
    """Banconote a ventaglio: dorso dietro, pollici davanti."""
    c = k.c
    skin = c["skin"]
    for s in (-1, 1):
        X = lambda dx: 540 + s * dx
        for j in range(3):
            y = 1128 + j * 25
            k.shape(smooth([(X(110), y - 4), (X(60), y - 8), (X(30), y + 4), (X(38), y + 20), (X(62), y + 20), (X(110), y + 22)]), skin, 9, line=4)
    for dx, ang in ((-58, -22), (-6, -3), (50, 17)):
        note(k, 540 + dx, 1070 + abs(dx) * .3, ang)
    for s in (-1, 1):
        X = lambda dx: 540 + s * dx
        k.shape(smooth([(X(132), 1102), (X(96), 1092), (X(78), 1130), (X(84), 1185), (X(118), 1198), (X(142), 1160)]), skin, 18, line=5)
        k.shape(smooth([(X(104), 1106), (X(66), 1108), (X(24), 1128), (X(14), 1148), (X(30), 1160), (X(62), 1148), (X(104), 1148)]), skin, 12, line=5)
        k.shape(oval(X(28), 1143, 11, 8, s * 20), mix(skin, c["white"], .4), 0, line=2)
        k.stroke(smooth([(X(68), 1122), (X(74), 1136), (X(70), 1146)], False), 3, mix(skin, c["ink"], .45))


def head(k):
    c = k.c
    skin, hair, ink = c["skin"], c["hair"], c["ink"]
    line = mix(skin, ink, .55)
    for s in (-1, 1):                                               # orecchie
        k.shape(oval(540 + s * 205, 752, 40, 58, s * 12), skin, 16, line=5)
        k.stroke(smooth([(540 + s * 196, 724), (540 + s * 226, 742), (540 + s * 218, 772), (540 + s * 202, 782)], False), 4, line)
        k.stroke(smooth([(540 + s * 205, 745), (540 + s * 214, 760), (540 + s * 202, 766)], False), 3, line)
    k.shape(smooth([(540, 465), (672, 492), (736, 600), (742, 740), (712, 850), (636, 935), (576, 968), (504, 968),
                    (444, 935), (368, 850), (338, 740), (344, 600), (408, 492)]), skin, 40, line=6)
    for s in (-1, 1):
        k.shape(oval(540 + s * 134, 818, 40, 20), mix(skin, (224, 90, 80), .28), 0, line=0, flat=True)
        for dx, dy in ((100, 788), (124, 798), (146, 784)):          # lentiggini
            k.shape(oval(540 + s * dx, dy, 4, 4), line, 0, line=0, flat=True)
    for s in (-1, 1):                                               # occhi
        x = 540 + s * 88
        eye = smooth([(x - 50, 722), (x - 26, 692), (x + 8, 684), (x + 40, 697), (x + 52, 722), (x + 30, 752), (x - 6, 760), (x - 36, 746)])
        k.shape(eye, c["white"], 10, line=3)
        k.shape(oval(x - s * 6, 723, 28, 31), (112, 74, 42), 0, line=3)
        k.shape(oval(x - s * 6, 724, 19, 22), (74, 46, 26), 0, line=0)
        k.shape(oval(x - s * 6, 724, 12, 14), ink, 0, line=0)
        k.shape(oval(x - s * 6 + 10, 712, 8, 8), (255, 255, 255), 0, line=0)
        k.shape(oval(x - s * 6 - 9, 734, 4, 4), (255, 255, 255), 0, line=0)
        k.stroke(smooth([(x - 54, 724), (x - 28, 692), (x + 8, 682), (x + 42, 695), (x + 56, 722)], False), 9)
        k.stroke([(x + s * 50, 706), (x + s * 66, 696)], 6)          # ciglio
        k.stroke(smooth([(x - 40, 668), (x, 656), (x + 40, 666)], False), 3, line)
        brow = smooth([(x + s * 68, 644), (x + s * 14, 610), (x - s * 56, 622), (x - s * 54, 640), (x + s * 10, 632), (x + s * 66, 652)])
        k.shape(brow, hair, 8, line=3)
    k.stroke(smooth([(556, 735), (550, 795), (574, 826), (558, 846), (536, 842)], False), 5, line)
    k.stroke(smooth([(506, 832), (512, 846), (530, 846)], False), 5, line)
    k.shape(oval(550, 812, 9, 16), mix(skin, c["white"], .45), 0, line=0, flat=True)
    # bocca: sorriso aperto con denti, lingua e fossette
    k.shape(smooth([(468, 874), (505, 880), (540, 884), (578, 878), (616, 866), (602, 908), (572, 930), (538, 936), (502, 926), (480, 904)]),
            (110, 36, 38), 0, line=5)
    k.shape(smooth([(478, 880), (540, 890), (606, 874), (596, 894), (540, 904), (488, 896)]), c["white"], 0, line=2)
    k.shape(smooth([(506, 922), (540, 908), (574, 922), (540, 932)]), (218, 104, 100), 0, line=0)
    for s, y in ((-1, 874), (1, 866)):
        k.stroke(smooth([(540 + s * 82, y - 12), (540 + s * 88, y), (540 + s * 80, y + 14)], False), 4, line)
    k.stroke(smooth([(512, 954), (540, 960), (566, 954)], False), 3, line)
    # capelli
    k.shape(smooth([(338, 720), (306, 590), (342, 468), (438, 398), (540, 402), (648, 388), (738, 462), (776, 572),
                    (742, 718), (728, 640), (704, 580), (672, 548), (622, 588), (600, 532), (522, 580), (470, 556),
                    (410, 570), (376, 620), (356, 720)]), hair, 46, line=6)
    k.shape(smooth([(408, 455), (436, 360), (524, 306), (648, 312), (722, 376), (652, 368), (706, 438), (618, 408),
                    (548, 440), (470, 468)]), hair, 30, line=6)
    light = mix(hair, c["white"], .22)
    dark = mix(hair, ink, .5)
    for pts in ([(428, 430), (492, 360), (580, 336)], [(470, 440), (540, 385), (640, 372)], [(360, 590), (380, 500), (448, 446)],
                [(590, 455), (670, 470), (730, 556)], [(520, 540), (560, 480), (650, 476)]):
        k.stroke(smooth(pts, False), 5, light)
    for pts in ([(450, 540), (480, 480), (548, 458)], [(622, 570), (650, 520), (712, 560)], [(352, 660), (340, 580), (372, 520)]):
        k.stroke(smooth(pts, False), 5, dark)


def tino(k):
    legs(k)
    torso(k)
    arms(k)
    hands(k)
    k.tf = lambda x, y: (540 + (x - 540) * .7, 800 + (y - 968) * .7)
    head(k)
    k.tf = lambda x, y: (x, y)


def finish(k, key):
    st = k.st
    if key in ("A", "AB"):
        k.glow(700, 560, 520, (255, 196, 110, 60))
        k.paste((255, 222, 150, 30), _cone(), (0, 0))
    img = k.im.resize((W, H), Image.LANCZOS).convert("RGB")
    # vignetta
    dark = {"A": .72, "AB": .62, "B": .30, "C": .18, "D": 0}[key]
    if dark:
        v = Image.new("L", (270, 480), 255)
        ImageDraw.Draw(v).ellipse([-30, 20, 300, 450], fill=0)
        v = v.filter(ImageFilter.GaussianBlur(55)).resize(img.size).point(lambda p: int(p * dark))
        img = Image.composite(Image.new("RGB", img.size, (22, 10, 14)), img, v)
    if key in ("B", "C", "AB"):                                                 # grana della carta
        random.seed(3)
        noise = Image.frombytes("L", (540, 960), random.randbytes(540 * 960)).resize(img.size, Image.BILINEAR)
        img = Image.blend(img, ImageChops.overlay(img, noise.convert("RGB")), .30 if key == "C" else .20)
    d = ImageDraw.Draw(img)
    d.ellipse([40, 30, 170, 160], fill=(30, 20, 18))
    d.text((105, 95), key, font=ImageFont.truetype(FONT, 82 if len(key) == 1 else 60), fill=(255, 250, 238), anchor="mm")
    d.text((540, 1840), st["name"], font=ImageFont.truetype(FONT, 56), fill=(255, 250, 238), anchor="mm",
           stroke_width=9, stroke_fill=(30, 20, 18))
    return img


def _cone():
    m = Image.new("L", (W // 4, H // 4))
    ImageDraw.Draw(m).polygon([(160, 80), (190, 80), (270, 440), (50, 440)], fill=255)
    return m.filter(ImageFilter.GaussianBlur(9)).resize((W * S, H * S))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    keys = ("A", "AB", "B")
    sheet = Image.new("RGB", (W * 3 + 60, H), "white")
    for i, key in enumerate(keys):
        k = Canvas(STYLES[key])
        room(k)
        chair(k)
        tino(k)
        img = finish(k, key)
        img.save(OUT / f"stile-{key}.png")
        sheet.paste(img, (i * (W + 30), 0))
    sheet.resize((sheet.width // 2, sheet.height // 2), Image.LANCZOS).save(OUT / "confronto.png")
    print(OUT / "confronto.png")


if __name__ == "__main__":
    main()
