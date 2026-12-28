#!/usr/bin/env python3
"""Studi di stile di Tino Alverde: stesso personaggio, quattro trattamenti grafici.

Uso: python3 SOCIAL/video/tino.py  ->  SOCIAL/clip-social/tino/stile-AB.png (stile scelto: contorni di B, luci di A)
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
    "AB": dict(name="A + B", line=7, shadow=.72, hatch=9, rim=True, grad=False, drop=False, dots=False,
               pal=dict(wall=(214, 180, 138), panel=(112, 136, 126), floor=(124, 78, 52), sky=(48, 70, 116))),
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
        self.im = Image.new("RGBA", (W * S, H * S), self.c["wall"] + (255,))

    def paste(self, color, mask, at):
        layer = Image.new("RGBA", mask.size, color[:3] + (0,))
        layer.putalpha(mask if len(color) == 3 else mask.point(lambda v: v * color[3] // 255))
        self.im.alpha_composite(layer, at)

    def shape(self, pts, color, shade=26, line=None, flat=False, tex=None):
        st = self.st
        pts = [(x * S, y * S) for x, y in pts]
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
        if tex is not None:
            patch = tex.crop((x0, y0, x1, y1))
            patch.putalpha(ImageChops.multiply(patch.getchannel("A"), mask))
            self.im.alpha_composite(patch, (x0, y0))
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
                self.paste(shadow if tex is None else (0, 0, 0, 125), dark, (x0, y0))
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
        pts = [(x * S, y * S) for x, y in pts]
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
    # calendario
    k.shape(box(850, 560, 1030, 780, 10), c["white"], 12)
    k.shape(box(850, 560, 1030, 615, 10), (190, 50, 44), 10)
    d = ImageDraw.Draw(k.im)
    d.text((940 * S, 700 * S), "1", font=ImageFont.truetype(FONT, 110 * S), fill=c["ink"], anchor="mm")
    # lampada
    k.stroke([(700, -20), (700, 190)], 7)
    k.shape(smooth([(650, 190), (750, 190), (835, 300), (700, 318), (565, 300)]), c["metal"], 40)
    k.shape(oval(700, 318, 46, 26), (255, 226, 130), 0, line=4)
    # mensola con salvadanaio
    k.shape(box(820, 940, 1060, 975, 6), c["wood"], 10)
    for x in (855, 915, 975):
        k.shape(box(x, 900, x + 26, 945, 8), c["pig"], 6, line=4)
    k.shape(oval(935, 875, 92, 68), c["pig"], 28)
    k.shape([(975, 820), (1012, 790), (1010, 842)], c["pig"], 8)
    k.shape(oval(1022, 885, 28, 32), mix(c["pig"], c["white"], .2), 8, line=4)
    k.shape(oval(975, 855, 8, 9), c["ink"], 0, line=0)
    k.stroke([(900, 816), (945, 812)], 9)
    # pianta
    for ang, ln in ((-38, 190), (-14, 260), (10, 230), (34, 170)):
        cx = 110 + math.sin(math.radians(ang)) * ln / 2
        cy = 1400 - math.cos(math.radians(ang)) * ln / 2
        k.shape(oval(cx, cy, 30, ln / 2, ang), c["plant"], 16, line=4)
    k.shape([(45, 1390), (175, 1390), (152, 1540), (68, 1540)], c["top"], 22)


def chair(k):
    c = k.c
    for x in (212, 820):
        k.shape(box(x, 790, x + 48, 1760, 20), c["wood"], 20)
        k.shape(oval(x + 24, 782, 37, 37), c["wood"], 16)
    for y in (850, 990, 1130):
        k.shape(box(245, y, 835, y + 74, 24), c["wood"], 20)


def tiedye():
    """Spirale tie-dye su nero: bracci dal petto, striature radiali e colore che sbava."""
    w, h = W // 4, H // 4
    rnd = random.Random(21)
    streak = Image.frombytes("L", (240, 1), rnd.randbytes(240)).resize((1440, 1), Image.BICUBIC).load()
    grain = Image.frombytes("L", (90, 160), rnd.randbytes(90 * 160)).resize((w, h), Image.BICUBIC).load()
    alpha = bytearray(w * h)
    for y in range(h):
        for x in range(w):
            dx, dy = x - 135, y - 300
            r, a = math.hypot(dx, dy), math.atan2(dy, dx)
            ray = (streak[int((a / (2 * math.pi) + .5) * 1439 + r * 1.6) % 1440, 0] - 128) / 128
            v = math.sin(4 * a + r / 8.5 + 1.1 * ray + (grain[x, y] - 128) / 260)
            alpha[y * w + x] = int(245 * max(0, min(1, (v + .15 * ray - .25) * 1.35)) ** 1.1)
    out = Image.new("RGBA", (W * S, H * S), (212, 208, 222, 255))
    out.putalpha(Image.frombytes("L", (w, h), bytes(alpha)).resize(out.size, Image.BICUBIC))
    return out


def zipper(k):
    k.shape(box(526, 1070, 554, 1436, 8), (52, 48, 56), 0, line=3)
    for i, y in enumerate(range(1078, 1430, 11)):
        x = 533 if i % 2 else 540
        k.shape(box(x, y, x + 8, y + 8, 2), (196, 198, 206), 0, line=0)
    k.shape(box(528, 1088, 552, 1108, 6), (196, 198, 206), 5, line=3)
    k.shape(box(532, 1105, 548, 1150, 8), (176, 178, 188), 6, line=3)
    k.shape(box(537, 1128, 543, 1142, 3), (52, 48, 56), 0, line=0)


def tino(k):
    dye = tiedye()
    c = k.c
    top, skin, hair = (36, 32, 40), c["skin"], c["hair"]
    # gambe e scarpe
    for s in (-1, 1):
        x = 540 + s * 100
        k.shape(smooth([(x - 85, 1400), (x + 85, 1400), (x + 72, 1560), (x + 68, 1700), (x - 68, 1700), (x - 72, 1560)]),
                c["pants"], 34)
        k.shape(smooth([(x - 82, 1680), (x + 82, 1680), (x + 102 + s * 8, 1750), (x, 1775), (x - 102 + s * 8, 1750)]),
                c["white"], 24)
        k.stroke([(x - 88, 1742), (x + 88, 1742)], 9, (190, 50, 44))
    k.shape(box(300, 1380, 780, 1450, 30), c["pants"], 24)
    # cappuccio e busto
    k.shape(smooth([(360, 1010), (540, 930), (720, 1010), (690, 1090), (390, 1090)]), mix(top, c["ink"], .18), 24, tex=dye)
    k.shape(smooth([(385, 1020), (540, 1000), (695, 1020), (772, 1120), (760, 1300), (775, 1415),
                    (540, 1440), (305, 1415), (320, 1300), (308, 1120)]), top, 48, tex=dye)
    k.shape(smooth([(400, 1285), (540, 1265), (680, 1285), (715, 1385), (540, 1398), (365, 1385)]),
            mix(top, c["ink"], .08), 18, line=4, tex=dye)
    k.shape(smooth([(470, 1000), (540, 990), (610, 1000), (580, 1070), (540, 1092), (500, 1070)]), c["white"], 14)
    for s in (-1, 1):
        k.stroke(smooth([(540 + s * 52, 1055), (540 + s * 62, 1140), (540 + s * 50, 1215)], False), 9, c["white"])
        k.shape(box(540 + s * 50 - 9, 1205, 540 + s * 50 + 9, 1245, 6), (196, 198, 206), 5, line=3)
    zipper(k)
    # braccia
    for s in (-1, 1):
        X = lambda dx: 540 + s * dx
        k.shape(smooth([(X(165), 1045), (X(250), 1085), (X(292), 1200), (X(268), 1300), (X(150), 1325),
                        (X(85), 1285), (X(105), 1230), (X(185), 1215), (X(180), 1140)]), top, 34, tex=dye)
        k.shape(oval(X(92), 1258, 34, 46, s * 25), mix(top, c["ink"], .2), 10)
    # banconote
    for i, (ang, dx) in enumerate(((-22, -55), (-4, -8), (15, 45))):
        cx, cy = 540 + dx, 1190 + abs(dx) * .25
        a = math.radians(ang)
        rot = lambda x, y: (cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a))
        k.shape([rot(-60, -105), rot(60, -105), rot(60, 105), rot(-60, 105)], c["note"], 16)
        k.shape([rot(-42, -86), rot(42, -86), rot(42, 86), rot(-42, 86)], mix(c["note"], c["white"], .4), 0, line=3)
        k.shape(oval(*rot(0, -38), 27, 27), c["note"], 8, line=3)
    # mani
    for s in (-1, 1):
        X = lambda dx: 540 + s * dx
        k.shape(smooth([(X(105), 1210), (X(50), 1228), (X(22), 1262), (X(45), 1300), (X(100), 1305), (X(125), 1260)]),
                skin, 20)
        for j in range(3):
            k.shape(oval(X(38 + j * 4), 1238 + j * 27, 40, 15, -s * 12), skin, 8, line=4)
    # collo e orecchie
    k.shape(box(490, 915, 590, 1020, 40), mix(skin, c["ink"], .1), 20)
    for s in (-1, 1):
        k.shape(oval(540 + s * 208, 745, 44, 60, s * 14), skin, 16)
        k.stroke(smooth([(540 + s * 200, 718), (540 + s * 228, 742), (540 + s * 208, 776)], False), 5)
    # testa
    k.shape(smooth([(540, 465), (680, 495), (745, 620), (748, 760), (700, 885), (610, 958), (540, 972),
                    (470, 958), (380, 885), (332, 760), (335, 620), (400, 495)]), skin, 42)
    # occhi
    for s in (-1, 1):
        x = 540 + s * 88
        k.shape(oval(x, 718, 62, 70), c["white"], 14, line=5)
        k.shape(oval(x - s * 8, 728, 31, 35), (96, 62, 36), 0, line=4)
        k.shape(oval(x - s * 8, 729, 16, 19), c["ink"], 0, line=0)
        k.shape(oval(x - s * 8 + 11, 715, 10, 10), (255, 255, 255), 0, line=0)
        k.stroke(smooth([(x - 66, 700), (x, 645), (x + 66, 700)], False), 9)
        k.stroke(smooth([(x + s * 66, 640), (x + s * 4, 608), (x - s * 62, 616)], False), 22, hair)
    # naso
    k.stroke(smooth([(552, 740), (548, 795), (575, 822), (548, 842), (516, 832)], False), 6)
    # bocca
    mouth = smooth([(455, 872), (540, 884), (625, 866), (600, 918), (540, 938), (484, 922)])
    k.shape(mouth, (104, 34, 36), 0, line=6)
    k.shape(smooth([(466, 878), (540, 888), (614, 874), (596, 896), (540, 905), (488, 898)]), c["white"], 0, line=3)
    k.shape(oval(540, 921, 38, 12), (214, 98, 96), 0, line=0)
    fade(k)
    curls(k)


def fade(k):
    """Low fade: lati corti e pieni, continui con i ricci, che sfumano nella pelle solo all'altezza dell'orecchio."""
    size, hair, ink = k.im.size, k.c["hair"], k.c["ink"]
    mirror = lambda pts, flip: [((1080 - x if flip else x) * S, y * S) for x, y in pts]
    side = [(420, 505), (392, 545), (388, 600), (372, 648), (371, 700), (362, 752), (340, 768),
            (329, 730), (325, 650), (328, 580), (345, 515), (385, 470)]
    mask, edge = Image.new("L", size), Image.new("L", size)
    for flip in (False, True):
        ImageDraw.Draw(mask).polygon(mirror(smooth(side), flip), fill=255)
        ImageDraw.Draw(edge).line(mirror(smooth([(325, 690), (325, 620), (329, 565), (346, 510), (390, 462)], False), flip),
                                  fill=255, width=k.st["line"] * S)
        ImageDraw.Draw(edge).line(mirror(smooth([(420, 505), (392, 545), (388, 600), (372, 648), (371, 690)], False), flip),
                                  fill=255, width=(k.st["line"] - 2) * S)
    ramp = Image.new("L", (1, H))                                    # più visibile, e finisce al sopracciglio (y 625)
    ramp.putdata([int(255 * max(0, min(1, (628 - y) / 105)) ** .9) for y in range(H)])
    ramp = ramp.resize(size)
    k.paste(mix(hair, k.c["skin"], .06), ImageChops.multiply(mask, ramp).point(lambda v: v * 245 // 255), (0, 0))
    k.paste(ink, ImageChops.multiply(edge, ramp), (0, 0))
    grain = Image.new("L", size)                                     # capello cortissimo: trattini fitti
    gd = ImageDraw.Draw(grain)
    rnd = random.Random(9)
    for y in range(470, 770, 6):
        for x in list(range(322, 422, 6)) + list(range(658, 758, 6)):
            px, py = (x + rnd.uniform(-2, 2)) * S, (y + rnd.uniform(-2, 2)) * S
            gd.line([(px, py), (px + rnd.uniform(-2, 2) * S, py + 4 * S)], fill=140, width=S)
    soft = ramp.point(lambda v: min(255, v * 2))
    k.paste(mix(hair, ink, .35), ImageChops.multiply(ImageChops.multiply(grain, mask), soft), (0, 0))


def curls(k):
    """Ricci sopra: cupola che segue il cranio, con ciocche affusolate dall'alto verso la fronte."""
    c, hair = k.c, k.c["hair"]
    ink, dark, light = c["ink"], mix(hair, c["ink"], .38), mix(hair, (255, 214, 160), .30)
    rnd = random.Random(5)
    dome = [(362, 540), (358, 505), (378, 470), (408, 444), (445, 424), (490, 410), (540, 405),
            (590, 410), (635, 424), (672, 444), (702, 470), (722, 505), (718, 540)]
    trim = lambda x, y: 540 + (x - 540) * (1 - .085 * max(0, min(1, (y - 405) / 70)))   # più corti ai lati in alto
    dome = [(trim(x, y), y) for x, y in dome]
    mass = Image.new("L", k.im.size)
    md = ImageDraw.Draw(mass)
    md.polygon([(x * S, y * S) for x, y in dome + [(660, 525), (540, 515), (420, 525)]], fill=255)
    for i, (x, y) in enumerate(dome):
        r = 20 if i in (0, len(dome) - 1) else 25 if i in (1, len(dome) - 2) else 31 if i in (2, len(dome) - 3) else 38
        md.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=255)
    k.paste(ink, mass.filter(ImageFilter.MaxFilter(st_width(k) * 2 * S + 1)), (0, 0))
    k.paste(dark, mass, (0, 0))

    def ribbon(pts, widths, color):
        d = ImageDraw.Draw(k.im)
        for (x, y), w in zip(pts, widths):
            r = w * S / 2
            d.ellipse([x * S - r, y * S - r, x * S + r, y * S + r], fill=color)

    def lock(x, y, r, start, turn, width):
        sweep = rnd.uniform(215, 320)
        n = 90
        pts, widths = [], []
        for i in range(n):
            t = i / (n - 1)
            a = math.radians(start + turn * sweep * t)
            rr = r * (1 - .5 * t)
            pts.append((x + rr * math.cos(a), y + rr * math.sin(a)))
            widths.append(width * (.55 + .45 * math.sin(math.pi * min(t * 1.6, 1) / 1.6 + .35)) * (1 - t ** 2.2) + 3)
        ribbon(pts, [w + 9 for w in widths], ink)
        ribbon(pts, widths, hair)
        ribbon([(px - 3, py + 5) for px, py in pts[4:70]], [w * .42 for w in widths[4:70]], mix(hair, ink, .2))
        ribbon([(px + 2, py - 5) for px, py in pts[8:46]],
               [max(w * .2 * math.sin(math.pi * i / 37), 1) for i, w in enumerate(widths[8:46])], light)

    rows = (  # (x, y, raggio)
        [(450, 428, 27), (508, 410, 29), (570, 410, 29), (630, 428, 27)],
        [(390, 472, 27), (450, 462, 30), (512, 448, 31), (574, 449, 31), (636, 463, 30), (692, 474, 26)],
        [(368, 516, 22), (418, 505, 29), (480, 492, 31), (544, 488, 31), (608, 493, 31), (666, 507, 28), (714, 517, 21)],
        [(436, 534, 24), (500, 529, 27), (570, 530, 27), (640, 537, 23)],     # ciocche sulla fronte
    )
    for row in rows:
        for x, y, r in row:
            turn = rnd.choice((1, 1, -1)) * (1 if x < 540 else -1)
            rv = r * rnd.uniform(.92, 1.14)
            lock(trim(x, y) + rnd.randint(-6, 6), y + rnd.randint(-5, 5), rv,
                 rnd.randint(150, 290) if turn == 1 else rnd.randint(-110, 30), turn, rv * .8)


def st_width(k):
    return max(k.st["line"], 4) // 1


def finish(k, key):
    st = k.st
    if key in ("A", "AB"):
        k.glow(700, 560, 520, (255, 196, 110, 60))
        k.paste((255, 222, 150, 30), _cone(), (0, 0))
    img = k.im.resize((W, H), Image.LANCZOS).convert("RGB")
    # vignetta
    dark = {"A": .72, "AB": .58, "B": .30, "C": .18, "D": 0}[key]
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
    k = Canvas(STYLES["AB"])
    room(k)
    chair(k)
    tino(k)
    finish(k, "AB").save(OUT / "stile-AB.png")
    print(OUT / "stile-AB.png")


if __name__ == "__main__":
    main()
