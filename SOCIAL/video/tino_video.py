#!/usr/bin/env python3
"""Prova animata di Tino, «Il 20 del mese», a partire dall'illustrazione generata con Gemini.

Uso: python3 SOCIAL/video/tino_video.py  ->  SOCIAL/clip-social/tino/tino-prova.mp4
"""
import math, random, struct, subprocess, wave
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageEnhance, ImageChops

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "clip-social" / "tino"
SRC = OUT / "ai" / "tino-felice.jpeg"
FONT = str(ROOT / "landing" / "fonts" / "SpaceGrotesk-Bold.ttf")
W, H, FPS, SR = 1080, 1920, 30, 44100
BEAT = 60 / 112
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


def layers():
    """Sfondo senza testa, testa ritagliata, una banconota."""
    img = Image.open(SRC).convert("RGB")
    k = W / 1449
    img = img.resize((W, round(img.height * W / img.width)), Image.LANCZOS).crop((0, 0, W, H))
    P = lambda pts: [(x * k, y * k) for x, y in pts]

    def mask(pts, grow=0, blur=0.0):
        m = Image.new("L", (W, H))
        ImageDraw.Draw(m).polygon(P(pts), fill=255)
        if grow:
            m = m.filter(ImageFilter.MaxFilter(grow * 2 + 1))
        return m.filter(ImageFilter.GaussianBlur(blur)) if blur else m

    # parete pulita presa a destra della testa, specchiata a piastrelle per coprire il buco
    tile = img.crop((int(905 * k), int(470 * k), int(1100 * k), int(720 * k)))
    wall = Image.new("RGB", (W, H))
    for j, y in enumerate(range(0, H, tile.height)):
        for i, x in enumerate(range(0, W, tile.width)):
            t = tile.transpose(Image.FLIP_LEFT_RIGHT) if i % 2 else tile
            wall.paste(t.transpose(Image.FLIP_TOP_BOTTOM) if j % 2 else t, (x, y))
    body = img.copy()
    body.paste(wall, (0, 0), mask(HEAD, 8, 3))
    # collo: la pelle sotto il mento viene allungata verso l'alto, dietro la testa
    box = tuple(int(v * k) for v in (657, 893, 797, 915))
    x0, y0, x1, y1 = (int(v * k) for v in (657, 772, 797, 893))
    neck = img.crop(box).resize((x1 - x0, y1 - y0), Image.BICUBIC)
    body.paste(neck, (x0, y0), mask(NECK, blur=1).crop((x0, y0, x1, y1)))
    d = ImageDraw.Draw(body)
    for x in (657, 797):
        d.line(P([(x, 790), (x, 890)]), fill=INK, width=4)
    head = img.convert("RGBA")
    head.putalpha(mask(HEAD, 1, 1))
    note = Image.new("RGBA", (96, 170))
    d = ImageDraw.Draw(note)
    d.rectangle((2, 2, 93, 167), fill=(152, 184, 122), outline=INK, width=5)
    d.rectangle((14, 16, 81, 153), outline=INK, width=3)
    d.ellipse((24, 56, 71, 112), fill=(110, 148, 90), outline=INK, width=3)
    d.text((48, 84), "€", font=font(40), fill=(214, 228, 180), anchor="mm")
    for y in range(20, 150, 9):
        d.line([(6, y + 12), (12, y)], fill=INK, width=2)
    return body, head, note, k


BODY, HEAD_IMG, NOTE_IMG, K = layers()


def scene(angle=0.0, dy=0.0, day=1, sweat=0, fly=None):
    img = BODY.copy()
    x0, y0, x1, y1 = (int(v * K) for v in CALENDAR)
    if day > 1:
        d = ImageDraw.Draw(img)
        d.rounded_rectangle((x0 + 6, y0 + 4, x1 - 6, y1 - 4), 8, fill=(240, 228, 198))
        d.text(((x0 + x1) // 2, (y0 + y1) // 2), str(day), font=font(112), anchor="mm",
               fill=RED if day >= 20 else INK)
    head = HEAD_IMG.copy()
    if sweat:
        d = ImageDraw.Draw(head)
        for x, y in ((668, 522), (806, 516), (838, 640), (628, 650))[:sweat]:
            x, y = x * K, y * K
            d.polygon([(x, y - 17), (x + 8, y + 2), (x - 8, y + 2)], fill=(146, 208, 232), outline=INK)
            d.ellipse((x - 9, y - 5, x + 9, y + 13), fill=(146, 208, 232), outline=INK, width=3)
    head = head.rotate(angle, Image.BICUBIC, center=(PIVOT[0] * K, PIVOT[1] * K), translate=(0, int(dy)))
    img.paste(head, (0, 0), head)
    if fly is not None:                                  # banconote che scappano
        for i in range(7):
            p = fly * 1.1 - i * .55
            p %= 3.9
            if fly * 1.1 < i * .55 or p > 1.3:
                continue
            side = -1 if i % 2 else 1
            x = 540 + side * (60 + 520 * p / 1.3) + 40 * math.sin(p * 9 + i)
            y = 820 - 760 * p / 1.3 + 180 * (p / 1.3) ** 2
            n = NOTE_IMG.rotate(side * 260 * p + i * 40, Image.BICUBIC, expand=True)
            img.paste(n, (int(x - n.width / 2), int(y - n.height / 2)), n)
    return img


def camera(img, zoom, cx=540, cy=960):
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


def text(img, xy, s, size, fill=WHITE, stroke=12):
    ImageDraw.Draw(img).text(xy, s, font=font(size), fill=fill, anchor="mm", stroke_width=stroke, stroke_fill=INK)


# ---------- audio ----------
def voice(line, idx):
    aiff, wav = OUT / f"v{idx}.aiff", OUT / f"v{idx}.wav"
    subprocess.run(["say", "-v", "Alice", "-r", "200", "-o", aiff, line], check=True)
    trim = "silenceremove=start_periods=1:start_threshold=-45dB,areverse," \
           "silenceremove=start_periods=1:start_threshold=-45dB,areverse"
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", aiff, "-af", trim,
                    "-ar", str(SR), "-ac", "1", "-c:a", "pcm_s16le", wav], check=True)
    with wave.open(str(wav)) as w:
        data = w.readframes(w.getnframes())
    aiff.unlink()
    wav.unlink()
    return [v / 32768 for v in struct.unpack(f"<{len(data) // 2}h", data)]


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
boom = synth(.8, lambda t: math.sin(2 * math.pi * 46 * t) * math.exp(-t * 4.5) + (rnd.random() * 2 - 1) * math.exp(-t * 25) * .5)

# (detto, mostrato, parole chiave, pausa dopo)
LINES = [
    ("Questo è Tino.", "Questo è Tino.", {"Tino."}, .2),
    ("Oggi ha preso mille e trecentocinquanta euro.", "Oggi ha preso 1.350 €.", {"1.350", "€."}, .3),
    ("Il venti del mese sarà a zero.", "Il 20 sarà a zero.", {"20", "zero."}, 4.2),
    ("Non ha speso troppo.", "Non ha speso troppo.", set(), .45),
    ("Non ha guardato avanti.", "Non ha guardato avanti.", {"guardato", "avanti."}, .7),
    ("Domani scopre come si fa.", "Domani scopre come si fa.", {"Domani"}, 1.0),
]


def build_audio():
    words, spans, clips, t = [], [], [], .3
    for i, (said, shown, keys, pause) in enumerate(LINES):
        clip = voice(said, i)
        dur = len(clip) / SR
        clips.append((t, clip))
        spans.append((t, t + dur))
        ws = shown.split(" ")
        total = sum(len(w) + 2 for w in ws)
        cur = t
        for w in ws:
            step = dur * (len(w) + 2) / total
            words.append((cur, cur + step, w, w in keys))
            cur += step
        t += dur + pause
    end = t
    buf = [0.0] * int(end * SR)
    for at, clip in clips:
        add(buf, at, clip)
    stop, back = spans[3][0] - .35, spans[5][0]
    at, n = .0, 0
    while at < end - .1:                                  # un colpo e l'altro; tace nella suspense
        if not stop <= at < back:
            add(buf, at, kick if n % 2 == 0 else clap, .45 if n % 2 == 0 else .3)
        at += BEAT
        n += 1
    add(buf, spans[1][0] + .9, ding, .35)
    add(buf, spans[2][0] + .9, boom, .6)
    start = spans[2][1] + .15
    for d in range(19):
        add(buf, start + d * (stop - start) / 19, tick, .4)
    for i in range(6):
        add(buf, start + i * .5, whoosh, .2)
    add(buf, spans[3][0] - .3, boom, .8)
    add(buf, spans[4][0] - .1, boom, .7)
    add(buf, back, ding, .4)
    peak = max(map(abs, buf))
    with wave.open(str(OUT / "audio.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(struct.pack(f"<{len(buf)}h", *(int(v / peak * 30000) for v in buf)))
    return words, spans, end


# ---------- montaggio ----------
def frame(t, words, spans):
    u = t / BEAT
    swing = math.cos(math.pi * u)
    swing = math.copysign(abs(swing) ** .5, swing)
    bob = 9 * abs(math.sin(math.pi * u))
    start, stop, back = spans[2][1] + .15, spans[3][0] - .35, spans[5][0]
    if t < spans[1][0]:                                   # primo piano sul viso
        img = camera(scene(5 * swing, bob), 2.1 - .15 * t, 544, 480)
    elif t < start:                                       # figura intera
        k = min((t - spans[1][0]) / .35, 1)
        img = camera(scene(5 * swing, bob), 1.95 - .95 * (1 - (1 - k) ** 3), 544, 480 + 480 * k)
    elif t < stop:                                        # i giorni passano
        p = (t - start) / (stop - start)
        base = scene(8 * swing, bob, day=1 + int(19 * p), sweat=int(4.9 * max(0, p - .2) / .8), fly=t - start)
        img = camera(mood(base, .85 * p), 1.0 + .12 * p + .025 * (1 - u % 1), 544, 800)
    elif t < back - .1:                                   # silenzio
        second = t >= spans[4][0] - .1
        base = mood(scene(-3 if second else 3, day=20, sweat=4), .9)
        img = camera(base, 2.6 if second else 1.8, 544, 500 if second else 620)
    else:
        k = min((t - back) / .5, 1)
        img = camera(mood(scene(6 * swing, bob, day=20), .9 * (1 - k)), 1.0)
    for a, b, word, key in words:
        if a <= t < b:
            pop = 1 + .22 * max(0, 1 - (t - a) / .1)
            size = int((150 if key else 108) * pop)
            text(img, (540, 1400), word.upper() if key else word, size, YELLOW if key else WHITE, 14)
    if t >= spans[1][0]:
        text(img, (540, 1850), "Dati di esempio", 36, WHITE, 5)
    return img


def main():
    words, spans, end = build_audio()
    ff = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24",
                           "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-i", OUT / "audio.wav",
                           "-c:v", "libx264", "-crf", "19", "-pix_fmt", "yuv420p", "-c:a", "aac",
                           "-shortest", OUT / "tino-prova.mp4"], stdin=subprocess.PIPE)
    s = [a for a, _ in spans]
    picks = [.6, s[1] + 1.2, s[2] + 1.0, spans[2][1] + .9, spans[2][1] + 2.2, s[3] - .5, s[3] + .5, s[4] + .5,
             s[5] + .2, s[5] + 1.2]
    wanted = {int(p * FPS): n for n, p in enumerate(picks)}
    sheet = Image.new("RGB", (360 * 5, 640 * 2), "white")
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
    print(f"{end:.1f} s -> {OUT / 'tino-prova.mp4'}")


if __name__ == "__main__":
    main()
