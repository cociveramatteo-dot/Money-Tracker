#!/usr/bin/env python3
"""Reel di Tino, «Il 20 del mese», montato dalle illustrazioni generate con Gemini (cartella ai/).

La voce è la registrazione ai/voce.wav.
Uso: python3 SOCIAL/video/tino_video.py  ->  SOCIAL/clip-social/tino/tino-reel.mp4
L'app si vede con gli occhi di Tino: ai/pov*.jpeg (schermo verde) + ai/app.mp4 (la registra registra-app.py).
Il motivetto con la testa che balla è un solo pezzo: il resto è voce, effetti e silenzio.
"""
import math, random, struct, subprocess, wave
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageEnhance, ImageChops

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "clip-social" / "tino"
AI = OUT / "ai"
FONT = str(ROOT / "landing" / "fonts" / "SpaceGrotesk-Bold.ttf")
W, H, FPS, SR = 1080, 1920, 30, 44100
BEAT = .36                                          # un colpo ogni 0,36 s, come nel video di riferimento
INK, WHITE, YELLOW, RED = (26, 18, 14), (255, 250, 238), (246, 190, 36), (222, 58, 44)

# coordinate riferite a un'immagine larga 1449 px
HEAD = [(588, 500), (596, 425), (650, 378), (730, 362), (815, 372), (872, 420), (886, 480), (878, 545), (866, 608),
        (886, 632), (884, 672), (868, 715), (843, 728), (826, 782), (790, 830), (748, 856), (712, 858), (672, 835),
        (636, 790), (616, 735), (592, 718), (574, 660), (573, 622), (592, 606), (586, 560)]
NECK = [(657, 772), (797, 772), (797, 884), (657, 884)]
PIVOT = (736, 835)
CALENDAR = (1158, 832, 1366, 1022)


def font(size):
    return ImageFont.truetype(FONT, size)


def load(name):
    img = Image.open(AI / f"tino-{name}.jpeg").convert("RGB")
    return img.resize((W, round(img.height * W / img.width)), Image.LANCZOS).crop((0, 0, W, H))


def layers(img):
    """Sfondo senza testa e testa ritagliata (stessa inquadratura per «felice» e «preoccupato»)."""
    k = W / 1449
    P = lambda pts: [(x * k, y * k) for x, y in pts]

    def mask(pts, grow=0, blur=0.0):
        m = Image.new("L", (W, H))
        ImageDraw.Draw(m).polygon(P(pts), fill=255)
        if grow:
            m = m.filter(ImageFilter.MaxFilter(grow * 2 + 1))
        return m.filter(ImageFilter.GaussianBlur(blur)) if blur else m

    tile = img.crop((int(905 * k), int(470 * k), int(1100 * k), int(720 * k)))      # parete pulita
    wall = Image.new("RGB", (W, H))
    for j, y in enumerate(range(0, H, tile.height)):
        for i, x in enumerate(range(0, W, tile.width)):
            t = tile.transpose(Image.FLIP_LEFT_RIGHT) if i % 2 else tile
            wall.paste(t.transpose(Image.FLIP_TOP_BOTTOM) if j % 2 else t, (x, y))
    body = img.copy()
    body.paste(wall, (0, 0), mask(HEAD, 8, 3))
    box = tuple(int(v * k) for v in (657, 893, 797, 915))                           # collo allungato
    x0, y0, x1, y1 = (int(v * k) for v in (657, 772, 797, 893))
    neck = img.crop(box).resize((x1 - x0, y1 - y0), Image.BICUBIC)
    body.paste(neck, (x0, y0), mask(NECK, blur=1).crop((x0, y0, x1, y1)))
    d = ImageDraw.Draw(body)
    for x in (657, 797):
        d.line(P([(x, 790), (x, 890)]), fill=INK, width=4)
    head = img.convert("RGBA")
    head.putalpha(mask(HEAD, 1, 1))
    return body, head


K = W / 1449
PICS = {n: load(n) for n in ("felice", "preoccupato", "disperato", "telefono", "occhi")}
RIG = {n: layers(PICS[n]) for n in ("felice", "preoccupato")}


def flying_note():
    note = Image.new("RGBA", (96, 170))
    d = ImageDraw.Draw(note)
    d.rectangle((2, 2, 93, 167), fill=(152, 184, 122), outline=INK, width=5)
    d.rectangle((14, 16, 81, 153), outline=INK, width=3)
    d.ellipse((24, 56, 71, 112), fill=(110, 148, 90), outline=INK, width=3)
    d.text((48, 84), "€", font=font(40), fill=(214, 228, 180), anchor="mm")
    return note


NOTE_IMG = flying_note()


def scene(name, angle=0.0, dy=0.0, day=1, fly=None):
    if name in RIG:
        body, head = RIG[name]
        img = body.copy()
        head = head.rotate(angle, Image.BICUBIC, center=(PIVOT[0] * K, PIVOT[1] * K), translate=(0, int(dy)))
        img.paste(head, (0, 0), head)
    else:
        img = PICS[name].copy()
    if day > 1 and name != "occhi":
        x0, y0, x1, y1 = (int(v * K) for v in CALENDAR)
        d = ImageDraw.Draw(img)
        left = x0 + (34 if name == "disperato" else 6)          # lì il gomito copre il bordo del calendario
        d.rounded_rectangle((left, y0 + 4, x1 - 6, y1 - 4), 8, fill=(240, 228, 198))
        d.text(((x0 + x1) // 2, (y0 + y1) // 2), str(day), font=font(112), anchor="mm", fill=RED if day >= 20 else INK)
    if fly is not None:                                  # banconote che scappano
        for i in range(12):
            p = fly - i * .3
            if not 0 <= p <= 1.2:
                continue
            side = -1 if i % 2 else 1
            x = 540 + side * (60 + 520 * p / 1.2) + 40 * math.sin(p * 9 + i)
            y = 860 - 760 * p / 1.2 + 180 * (p / 1.2) ** 2
            n = NOTE_IMG.rotate(side * 260 * p + i * 40, Image.BICUBIC, expand=True)
            img.paste(n, (int(x - n.width / 2), int(y - n.height / 2)), n)
    return img


def camera(img, zoom, cx=540, cy=960):
    zoom = max(zoom, 1.0)
    w, h = W / zoom, H / zoom
    x = min(max(cx - w / 2, 0), W - w)
    y = min(max(cy - h / 2, 0), H - h)
    return img.resize((W, H), Image.BICUBIC, box=(x, y, x + w, y + h))


def mood(img, amount):
    """0 = luce calda, 1 = stanza spenta e fredda."""
    if amount <= 0:
        return img
    img = ImageEnhance.Color(img).enhance(1 - .7 * amount)
    cold = ImageChops.multiply(img, Image.new("RGB", img.size, (112, 128, 168)))
    return Image.blend(img, cold, amount)


def only_red(img):
    """Tutto grigio tranne il rosso: il momento «ZERO»."""
    r, g, _ = img.split()
    red = ImageChops.subtract(r, g).point(lambda v: 255 if v > 95 else 0)
    gray = img.convert("L").convert("RGB")
    gray.paste(img, (0, 0), red)
    return gray


def hud(img, day, money):
    """Contatori in alto: giorno del mese e portafoglio."""
    d = ImageDraw.Draw(img)
    low = money < 300
    d.rounded_rectangle((50, 150, 350, 290), 24, fill=(250, 240, 214), outline=INK, width=8)
    d.rounded_rectangle((50, 150, 350, 198), 24, fill=RED, outline=INK, width=8)
    d.text((200, 175), "GIORNO", font=font(34), fill=WHITE, anchor="mm")
    d.text((200, 244), str(day), font=font(74), fill=RED if day >= 20 else INK, anchor="mm")
    d.rounded_rectangle((610, 150, 1030, 290), 24, fill=(250, 240, 214), outline=INK, width=8)
    d.text((820, 196), f"{money:,} €".replace(",", "."), font=font(64), fill=RED if low else INK, anchor="mm")
    d.rounded_rectangle((640, 240, 1000, 270), 12, fill=(210, 196, 164), outline=INK, width=4)
    if money > 0:
        d.rounded_rectangle((640, 240, 640 + max(30, 360 * money // 1350), 270), 12,
                            fill=RED if low else (96, 148, 92), outline=INK, width=4)


# ---------- visuale di Tino: i suoi occhi, le sue mani, l'app registrata nel simulatore ----------
NAT = 1512 / 1449                                       # coordinate di riferimento -> pixel dell'immagine originale


def pov_layer(name):
    """Immagine in prima persona + maschera e ombre dello schermo verde."""
    img = Image.open(AI / f"{name}.jpeg").convert("RGB")
    r, g, b = img.split()
    mask = ImageChops.subtract(g, ImageChops.lighter(r, b)).point(lambda v: 255 if v > 55 else 0)
    mask = mask.filter(ImageFilter.MaxFilter(3))
    return img, mask, g.point(lambda v: min(255, v * 255 // 222)), mask.getbbox()


POV = {touch: pov_layer("pov-tocco" if touch else "pov") for touch in (False, True)}
# (inizio, fine) di ogni schermata dentro ai/app.mp4, letti guardando il video: dopo una nuova registrazione
# vanno ricontrollati (i segnali del test non coincidono con i tempi del filmato).
SCREENS = {"sentiero": (29.5, 34.7), "budget": (38.6, 43.5), "categorie": (45.2, 50.5), "recupero": (54.6, 58.2)}
TOUCH = {"sentiero": (1.4, 2.1), "budget": (.5, 1.2), "categorie": (.6, 1.3), "recupero": (.2, .8)}  # pollice sullo schermo
_CLIPS = {}


def app_frame(name, k):
    """Fotogramma della registrazione: k secondi dopo l'inizio della schermata «name»."""
    if name not in _CLIPS:
        start, end = SCREENS[name]
        raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-ss", str(start), "-t", str(end - start), "-i", AI / "app.mp4",
                              "-vf", "scale=604:1312", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                             check=True, capture_output=True).stdout
        size = 604 * 1312 * 3
        _CLIPS[name] = [Image.frombytes("RGB", (604, 1312), raw[i:i + size]) for i in range(0, len(raw), size)]
    frames = _CLIPS[name]
    return frames[min(max(int(k * FPS), 0), len(frames) - 1)]


def pov(name, k, since, touch):
    img, mask, shade, box = POV[touch]
    img = img.copy()
    x0, y0, x1, y1 = box
    full = POV[False][3]                                # lo schermo intero, anche dove c'è il pollice
    fx0, fy0, fx1, fy1 = full
    # l'app intera dentro lo schermo: si toglie la barra di stato del simulatore (il telefono disegnato ha la sua
    # tacca) e si lascia un margine sopra e sotto, così la barra in basso non finisce negli angoli arrotondati
    shot = app_frame(name, k).crop((0, 90, 604, 1312))
    paper = shot.getpixel((4, 4))
    layer = Image.new("RGB", img.size)
    layer.paste(Image.new("RGB", (fx1 - fx0, fy1 - fy0), paper), (fx0, fy0))
    layer.paste(shot.resize((fx1 - fx0, fy1 - fy0 - 70), Image.LANCZOS), (fx0, fy0 + 48))
    lit = ImageChops.multiply(layer, Image.merge("RGB", (shade, shade, shade)))
    img.paste(lit, (0, 0), mask)
    d = ImageDraw.Draw(img)                              # il calendario segna lo stesso giorno della stanza
    cx0, cy0, cx1, cy1 = (int(v * NAT) for v in CALENDAR)
    d.rounded_rectangle((cx0 + 6, cy0 + 4, cx1 - 6, cy1 - 4), 8, fill=(240, 228, 198))
    d.text(((cx0 + cx1) // 2, (cy0 + cy1) // 2), "5", font=font(150), anchor="mm", fill=INK)
    ease = lambda v: (1 - math.cos(math.pi * min(max(v, 0), 1))) / 2
    # prima tutto quello che vede, poi si avvicina allo schermo, alla fine rialza lo sguardo
    z = 1.0 + .62 * ease((since - 1.0) / 1.1) - .42 * ease((k - 1.4) / .8) * (name == "recupero")
    w, h = img.width / z, img.height / z
    cx = 756 + 7 * math.sin(since * 1.7)
    cy = 1344 - 75 * min((z - 1) / .62, 1) + 9 * math.sin(since * 2.3)
    left = min(max(cx - w / 2, 0), img.width - w)
    top = min(max(cy - h / 2, 0), img.height - h)
    out = img.resize((W, H), Image.BICUBIC, box=(left, top, left + w, top + h))
    text(out, (540, 1870), "Dati di esempio", 34, WHITE, 5)
    return out


def blink(img, k):
    """Palpebre: 1 = occhi chiusi."""
    if k > 0:
        d = ImageDraw.Draw(img)
        h = int(1020 * min(k, 1))
        d.ellipse((-500, -700, 1580, h), fill=(14, 10, 8))
        d.rectangle((0, 0, W, max(h - 420, 0)), fill=(14, 10, 8))
        d.ellipse((-500, 1920 - h, 1580, 2620), fill=(14, 10, 8))
        d.rectangle((0, min(1920 - h + 420, H), W, H), fill=(14, 10, 8))
    return img


def covered(img, letter, label, x, k, color, badge):
    """Oggetto misterioso sotto il telo."""
    if k <= 0:
        return
    y = 1260 - int(70 * math.sin(min(k / .3, 1) * math.pi))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((x - 230, y + 250, x + 230, y + 320), 18, fill=(150, 96, 58), outline=INK, width=9)
    cloth = [(x - 200, y + 252), (x - 140, y), (x - 80, y + 44), (x, y - 76), (x + 70, y + 30),
             (x + 144, y - 24), (x + 200, y + 252)]
    d.polygon(cloth, fill=color)
    for off in range(-150, 170, 34):
        d.line([(x + off, y + 245), (x + off + 40, y + 150)], fill=tuple(c // 2 for c in color), width=5)
    d.line(cloth + cloth[:1], fill=INK, width=10, joint="curve")
    d.ellipse((x - 78, y - 236, x + 78, y - 80), fill=badge, outline=INK, width=10)
    d.text((x, y - 158), letter, font=font(100), fill=INK, anchor="mm")
    text(img, (x, y + 385), label, 52, WHITE, 9)


def text(img, xy, s, size, fill=WHITE, stroke=12):
    ImageDraw.Draw(img).text(xy, s, font=font(size), fill=fill, anchor="mm", stroke_width=stroke, stroke_fill=INK)


PANIC = 1.4                                             # secondi finali senza musica: disperazione


# ---------- audio ----------
def voice_track():
    """Voce registrata (ai/voce.wav, Google AI Studio), alla frequenza del montaggio."""
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", AI / "voce.wav", "-ar", str(SR), "-ac", "1",
                          "-f", "s16le", "-"], check=True, capture_output=True).stdout
    data = [v / 32768 for v in struct.unpack(f"<{len(raw) // 2}h", raw)]
    peak = max(map(abs, data))
    return [v / peak * .9 for v in data]


def add(buf, at, samples, gain=1.0):
    i0 = int(at * SR)
    for i, v in enumerate(samples[: max(0, len(buf) - i0)]):
        buf[i0 + i] += v * gain


def synth(dur, fn):
    return [fn(i / SR) for i in range(int(dur * SR))]


rnd = random.Random(7)
kick = synth(.22, lambda t: math.sin(2 * math.pi * (50 * t + 3 * (1 - math.exp(-t * 30)))) * math.exp(-t * 16))
clap = synth(.14, lambda t: (rnd.random() * 2 - 1) * math.exp(-t * 34) * .7 + math.sin(2 * math.pi * 820 * t) * math.exp(-t * 60) * .5)
whoosh = synth(.3, lambda t: (rnd.random() * 2 - 1) * math.sin(math.pi * t / .3) ** 3)
tick = synth(.07, lambda t: (rnd.random() * 2 - 1) * math.exp(-t * 110) + math.sin(2 * math.pi * 1900 * t) * math.exp(-t * 60))
ding = synth(.7, lambda t: (math.sin(2 * math.pi * 1568 * t) + .6 * math.sin(2 * math.pi * 2349 * t)) * math.exp(-t * 6) * .6)
click_ = synth(.09, lambda t: (rnd.random() * 2 - 1) * math.exp(-t * 90) + math.sin(2 * math.pi * 1400 * t) * math.exp(-t * 50))
boom = synth(.8, lambda t: math.sin(2 * math.pi * 46 * t) * math.exp(-t * 4.5) + (rnd.random() * 2 - 1) * math.exp(-t * 25) * .5)

# (mostrato, parole chiave, inizio e fine in voce.wav, inizio di ogni parola in voce.wav, pausa dopo)
# I tempi vengono dalla trascrizione Whisper della registrazione: se la voce cambia, vanno rifatti.
LINES = [
    ("Questo è Tino!", {"Tino!"}, (0, .95), (0, .45, .69), .12),
    ("E oggi ha preso ben 1.350\u00a0€!", {"1.350\u00a0€!"}, (1.33, 5.62), (1.37, 1.5, 1.76, 1.95, 2.43, 2.72), .1),
    ("Peccato che il 20 sarà a zero.", {"20", "zero."}, (6.34, 10.0), (6.38, 6.8, 7.07, 7.3, 8.05, 8.56, 8.75), 4.2),
    ("E non perché ha speso troppo:", set(), (10.62, 12.7), (10.66, 11.28, 11.45, 11.78, 12.02, 12.26), .25),
    ("perché non ha guardato avanti.", {"guardato", "avanti."}, (13.0, 14.76), (13.04, 13.3, 13.48, 13.61, 14.17), .55),
    ("Con Bucktrail, invece, lo vede prima!", {"Bucktrail,", "prima!"}, (15.27, 17.1),
     (15.32, 15.45, 15.82, 16.33, 16.48, 16.81), .35),
    ("Il Sentiero gli mostra come arriva a fine mese,", {"Sentiero"}, (17.43, 20.1),
     (17.47, 17.6, 17.98, 18.3, 18.65, 18.89, 19.31, 19.42, 19.66), .2),
    ("mette un tetto a ogni categoria,", {"tetto"}, (20.36, 21.95), (20.4, 20.57, 20.65, 20.92, 20.99, 21.27), .25),
    ("scopre cosa pesa di più", {"pesa"}, (22.11, 23.66), (22.15, 22.48, 22.84, 23.25, 23.35), .25),
    ("e tiene il conto di chi gli deve soldi!", {"deve", "soldi!"}, (23.91, 26.37),
     (23.95, 24.05, 24.28, 24.4, 24.7, 24.87, 25.13, 25.39, 25.73), .4),
    ("E domani scegli tu!", {"tu!"}, (27.02, 28.11), (27.07, 27.2, 27.6, 27.95), .15),
    ("A: gli abbonamenti.", {"A:"}, (28.71, 29.78), (28.76, 28.85, 29.0), .15),
    ("O B: i soldi prestati?", {"B:"}, (29.98, 31.45), (30.03, 30.26, 30.69, 30.85, 31.18), .15),
    ("Scrivilo nei commenti!", {"commenti!"}, (31.62, 32.95), (31.67, 32.31, 32.46), 2.4),
]


def build_audio():
    words, spans, clips, t = [], [], [], .2
    track = voice_track()
    for shown, keys, src, marks, pause in LINES:
        ws = shown.split(" ")
        if marks is None:                                 # solo scritta, senza voce
            dur = src
            starts = [t + dur * n / len(ws) for n in range(len(ws))]
        else:
            a, b = src
            dur = b - a
            clips.append((t, track[int(a * SR):int(b * SR)]))
            starts = [t + max(m - a, 0) for m in marks]
        assert len(starts) == len(ws), shown
        spans.append((t, t + dur))
        for w, x, y in zip(ws, starts, starts[1:] + [t + dur]):
            words.append((x, y, w, w in keys))
        t += dur + pause
    end = t
    buf = [0.0] * int(end * SR)
    for at, clip in clips:
        add(buf, at, clip)
    start, stop, back = spans[2][1] + .15, spans[3][0] - .3, spans[5][0] - .15
    at, n = start, 0
    while at < stop - PANIC:                              # un colpo e l'altro, solo nel pezzo del ballo
        if True:
            add(buf, at, kick if n % 2 == 0 else clap, .42 if n % 2 == 0 else .27)
        at += BEAT
        n += 1
    add(buf, spans[1][0] + 1.4, ding, .35)
    add(buf, spans[2][0] + 2.2, boom, .7)
    for d in range(19):
        add(buf, start + d * (stop - start) / 19, tick, .4)
    for i in range(11):
        add(buf, start + i * .38, whoosh, .18)
    for at, fx, g in [(stop + .05, boom, .8), (spans[4][0] - .1, boom, .7), (back, ding, .45), (back, whoosh, .3),
                      (spans[11][0] + .1, click_, .7), (spans[12][0] + .1, click_, .7), (spans[13][1] + .15, ding, .4),
                      (spans[5][0] + .35, whoosh, .35), (spans[6][0] + .9, click_, .3),
                      (stop - PANIC, boom, .7), (spans[6][0] - .1, whoosh, .3), (spans[7][0] - .1, whoosh, .3),
                      (spans[8][0] - .1, whoosh, .3), (spans[9][0] - .1, whoosh, .3)]:
        add(buf, at, fx, g)
    peak = max(map(abs, buf))
    with wave.open(str(OUT / "audio.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(struct.pack(f"<{len(buf)}h", *(int(v / peak * 30000) for v in buf)))
    return words, spans, end


# ---------- montaggio ----------
FACE, CAL = (542, 480), (900, 700)
# mentre passano i giorni: (immagine, zoom, centro) a stacchi di circa mezzo secondo
CUTS = [("felice", 1.0, (540, 960)), ("felice", 2.6, CAL), ("felice", 1.9, FACE), ("preoccupato", 1.0, (540, 960)),
        ("preoccupato", 2.6, CAL), ("preoccupato", 2.3, FACE), ("preoccupato", 1.4, (540, 760))]


def frame(t, words, spans):
    s = [a for a, _ in spans]
    start, stop, back = spans[2][1] + .15, s[3] - .3, s[5] - .15
    panic = stop - PANIC
    day, money = 1, 1350
    if t < s[1]:                                          # aggancio: primo piano
        img = camera(scene("felice"), 2.2 - .2 * t, *FACE)
    elif t < s[2]:                                        # zoom indietro
        k = min((t - s[1]) / .3, 1)
        img = camera(scene("felice"), 1.9 - .9 * (1 - (1 - k) ** 3), 542, 480 + 480 * k)
    elif t < start:                                       # «a ZERO»: tutto grigio, resta il rosso
        img = scene("felice", day=20)
        if t > s[2] + 2.2:
            img = camera(only_red(img), 2.4, *CAL)
            day, money = 20, 0
    elif t < panic:                                       # IL BALLO: motivetto, testa a ritmo, i giorni passano
        p = (t - start) / (panic - start)
        u = (t - start) / (2 * BEAT)
        swing = math.cos(math.pi * u)
        swing = math.copysign(abs(swing) ** .5, swing)
        day, money = 1 + int(17 * p), int(round((1350 - 1200 * p) / 10)) * 10
        i = min(int(p * len(CUTS)), len(CUTS) - 1)
        name, zoom, (cx, cy) = CUTS[i]
        img = scene(name, 11 * swing, 16 * abs(math.sin(math.pi * u)), day=day, fly=t - start)
        img = camera(mood(img, .6 * p), zoom * (1 + .05 * (1 - (2 * u) % 1)), cx, cy)
    elif t < stop:                                        # la musica si ferma: disperazione
        p = (t - panic) / PANIC
        day, money = 19 + int(p > .5), int(150 * (1 - min(p * 1.4, 1)) / 10) * 10
        img = scene("disperato", day=day, fly=t - start)
        img = camera(img, 1.0 + .9 * p, 555 + 8 * math.sin(t * 42), 960 - 460 * p)
    elif t < back:                                        # silenzio: solo gli occhi
        second = t >= s[4] - .1
        k = t - (s[4] - .1 if second else stop)
        img = camera(mood(PICS["occhi"], .55), (1.45 if second else 1.0) + .06 * k, 540, 800)
        day, money = None, None
    elif t < s[10] - .1:                                  # entra nei suoi occhi e usa l'app
        k = t - back
        if k < .65:                                       # si avvicina al suo viso e chiude gli occhi
            img = camera(scene("telefono", day=5), 1.3 + 2.4 * (k / .65) ** 2, 570, 620 - 180 * min(k / .5, 1))
            img = blink(img, (k - .4) / .25)
        else:
            since = k - .65
            name, local = "sentiero", since
            for n, other in ((9, "recupero"), (8, "categorie"), (7, "budget")):
                if t >= s[n] - .1:
                    name, local = other, t - (s[n] - .1)
                    break
            touch = TOUCH[name][0] <= local < TOUCH[name][1]
            img = blink(pov(name, local, since, touch), 1 - since / .25)
        day, money = None, None
    else:                                                 # A o B, poi invito
        img = mood(scene("preoccupato"), .35)
        covered(img, "A", "ABBONAMENTI", 280, t - s[11] - .1, (214, 150, 40), (246, 190, 36))
        covered(img, "B", "PRESTITI", 800, t - s[12] - .1, (52, 140, 132), (112, 208, 190))
        if t > spans[13][1] + .15:
            img = mood(img, .6)
            for n, (line, size, color) in enumerate((("IN ARRIVO SU", 78, WHITE), ("iPHONE E ANDROID", 78, YELLOW),
                                                     ("Iscriviti alla lista d'attesa", 58, WHITE), ("Gratis al lancio", 52, YELLOW))):
                text(img, (540, 560 + n * 120), line, size, color, 11)
        day, money = None, None
    if day is not None and t >= s[1]:
        hud(img, day, money)
    for a, b, word, key in words:
        if a <= t < b:
            pop = 1 + .2 * max(0, 1 - (t - a) / .1)
            size = int((110 if key else 82) * pop)
            y = 640 if t >= s[10] else 1700 if t >= s[5] else 1330
            text(img, (540, y), word.upper() if key else word, size, YELLOW if key else WHITE, 11)
    if s[1] <= t < stop:
        text(img, (540, 1800), "Dati di esempio", 34, WHITE, 5)
    return img


def main():
    words, spans, end = build_audio()
    ff = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24",
                           "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-i", OUT / "audio.wav",
                           "-c:v", "libx264", "-crf", "19", "-pix_fmt", "yuv420p", "-c:a", "aac",
                           "-shortest", OUT / "tino-reel.mp4"], stdin=subprocess.PIPE)
    picks = [end * (n + .5) / 15 for n in range(15)]
    wanted = {int(p * FPS): n for n, p in enumerate(picks)}
    sheet = Image.new("RGB", (360 * 5, 640 * 3), "white")
    for i in range(int(end * FPS)):
        img = frame(i / FPS, words, spans)
        if i in wanted:
            n = wanted[i]
            sheet.paste(img.resize((360, 640)), ((n % 5) * 360, (n // 5) * 640))
        ff.stdin.write(img.tobytes())
    ff.stdin.close()
    if ff.wait():
        raise SystemExit("ffmpeg ha fallito")
    (OUT / "audio.wav").unlink()
    sheet.save(OUT / "provino.png")
    print(f"{end:.1f} s -> {OUT / 'tino-reel.mp4'}")


if __name__ == "__main__":
    main()
