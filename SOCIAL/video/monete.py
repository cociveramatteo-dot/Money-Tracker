#!/usr/bin/env python3
"""Prova di gancio (7 s): monete che cadono in due barattoli, con suono. Uso: python3 SOCIAL/video/monete.py
Numeri: taglio Irpef 2027, fino a 500 € l'anno da 55.000 € di reddito, zero fino a 50.000 €."""
import math, random, struct, subprocess, sys, wave
from functools import lru_cache
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

SOCIAL = Path(__file__).resolve().parents[1]
OUT = SOCIAL / "clip-social/post-25/prova"
W, H, FPS, DUR, RATE = 1080, 1920, 30, 7.0, 44100
INK, GOLD, RED, GREEN = "#FFFFFF", "#FFC845", "#FF5A4E", "#5FD39B"
random.seed(7)


def font(size):
    return ImageFont.truetype(str(SOCIAL / "landing/fonts/SpaceGrotesk-Bold.ttf"), size)


def background():
    small = Image.new("RGB", (54, 96))
    for y in range(96):
        for x in range(54):
            d = min(1, math.hypot((x - 27) / 45, (y - 55) / 70))
            small.putpixel((x, y), tuple(round(a + (b - a) * d) for a, b in zip((38, 62, 55), (8, 12, 12))))
    return small.resize((W, H), Image.Resampling.BICUBIC).convert("RGBA")


@lru_cache(maxsize=None)
def coin(tilt):
    """Moneta vista di tre quarti; tilt 1..20 = quanto si vede la faccia."""
    s, r = 4, 46
    ry = max(5, r * tilt / 20)
    img = Image.new("RGBA", (r * 2 * s + 8, (r * 2 + 20) * s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy = img.width / 2, img.height / 2
    box = lambda dy, k=1.0: (cx - r * s * k, cy - ry * s * k + dy, cx + r * s * k, cy + ry * s * k + dy)
    for i in range(14 * s, 0, -2):
        d.ellipse(box(i), fill="#A8720F")
    d.ellipse(box(0), fill="#FFD666")
    d.ellipse(box(0, .76), fill="#F2B21E")
    if tilt > 9:
        face = Image.new("RGBA", (r * 2 * s, r * 2 * s), (0, 0, 0, 0))
        ImageDraw.Draw(face).text((r * s, r * s), "€", font=font(58 * s), fill="#9A6708", anchor="mm")
        face = face.resize((face.width, max(1, int(face.height * ry / r))))
        img.alpha_composite(face, (int(cx - face.width / 2), int(cy - face.height / 2)))
    return img.resize((img.width // s, img.height // s), Image.Resampling.LANCZOS)


JARS = (290, 790)
TOP, BOTTOM, HALF = 900, 1560, 215


def jar_layer(front):
    s = 2
    img = Image.new("RGBA", (W * s, H * s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for x in JARS:
        body = [(x - HALF) * s, TOP * s, (x + HALF) * s, BOTTOM * s]
        if front:
            d.rounded_rectangle(body, 70 * s, outline=(215, 240, 235, 170), width=7 * s)
            d.rounded_rectangle([(x - HALF - 14) * s, (TOP - 34) * s, (x + HALF + 14) * s, (TOP + 10) * s],
                                22 * s, fill=(200, 232, 225, 215))
            d.rounded_rectangle([(x - HALF + 28) * s, (TOP + 70) * s, (x - HALF + 56) * s, (BOTTOM - 130) * s],
                                14 * s, fill=(255, 255, 255, 40))
        else:
            d.rounded_rectangle(body, 70 * s, fill=(160, 220, 205, 26))
            d.ellipse([(x - HALF) * s, (BOTTOM - 20) * s, (x + HALF) * s, (BOTTOM + 50) * s], fill=(0, 0, 0, 90))
    return img.resize((W, H), Image.Resampling.LANCZOS)


def make_coins():
    """Ogni moneta: (istante di partenza, x, y d'arrivo, fase)."""
    coins, start = [], -.45
    for row in range(17):
        cols = 4 if row % 2 == 0 else 3
        for c in random.sample(range(cols), cols):
            x = JARS[0] + (c - (cols - 1) / 2) * 98 + random.uniform(-9, 9)
            y = BOTTOM - 55 - row * 30 + random.uniform(-6, 6)
            coins.append((start, x, y, random.uniform(0, 6.3)))
            start += .058
    return coins


COINS = make_coins()
GRAVITY, FROM = 4200, -80


def fall_time(y):
    return math.sqrt(2 * (y - FROM) / GRAVITY)


def draw_coin(img, t, start, x, y, phase):
    dt = t - start
    if dt < 0:
        return
    T = fall_time(y)
    if dt < T:
        cy, tilt = FROM + GRAVITY * dt * dt / 2, 1 + int(19 * abs(math.cos(phase + dt * 11)))
    else:
        after = dt - T
        cy, tilt = y - abs(math.sin(after * 17)) * 34 * math.exp(-after * 9), 8
    sprite = coin(tilt)
    img.alpha_composite(sprite, (int(x - sprite.width / 2), int(cy - sprite.height / 2)))


def label(img, xy, text, size, color, scale=1.0, alpha=1.0):
    if alpha <= 0 or scale < .05:
        return
    f = font(int(size * scale))
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.text((xy[0], xy[1] + 6), text, font=f, fill=(0, 0, 0, 150), anchor="mm")
    d.text(xy, text, font=f, fill=color, anchor="mm")
    if alpha < 1:
        layer.putalpha(layer.getchannel("A").point(lambda v: int(v * alpha)))
    img.alpha_composite(layer)


def moth(img, t):
    """La tarma che esce dal barattolo vuoto."""
    dt = t - 2.3
    if dt < 0:
        return
    x = JARS[1] + math.sin(dt * 4.2) * 90 + dt * 25
    y = BOTTOM - 120 - dt * 250 + math.sin(dt * 13) * 14
    d = ImageDraw.Draw(img)
    wing = 12 + 30 * abs(math.sin(dt * 26))
    for side in (-1, 1):
        d.polygon([(x, y), (x + side * 52, y - wing), (x + side * 40, y + 18)], fill="#C9BFA8")
    d.ellipse((x - 8, y - 20, x + 8, y + 24), fill="#8D816A")


def pop(t, at):
    """Comparsa con rimbalzo."""
    p = min(max((t - at) / .3, 0), 1)
    return 1 + 2.7 * (p - 1) ** 3 + 1.7 * (p - 1) ** 2


def frame(t, bg, back, front):
    img = bg.copy()
    img.alpha_composite(back)
    for c in COINS:
        draw_coin(img, t, *c)
    img.alpha_composite(front)
    moth(img, t)
    label(img, (W / 2, 280), "IL TAGLIO DELLE TASSE", 76, INK)
    label(img, (W / 2, 370), "DEL 2027", 76, GOLD)
    label(img, (JARS[0], 800), "+%d €" % (500 * min(max((t - .1) / 3.6, 0), 1)), 130, GREEN)
    label(img, (JARS[1], 800), "0 €", 130, RED, scale=1 + .12 * math.sin(min(max((t - 2.3) / .4, 0), 1) * math.pi))
    label(img, (JARS[0], 1650), "chi prende", 48, "#B9C7C2")
    label(img, (JARS[0], 1715), "55.000 €", 66, INK)
    label(img, (JARS[1], 1650), "chi ne prende", 48, "#B9C7C2")
    label(img, (JARS[1], 1715), "meno di 50.000", 58, INK)
    if t > 3.6:
        label(img, (JARS[1], 1060), "TU?", 150, INK, scale=pop(t, 3.6))
    if t > 5.2:
        shade = Image.new("RGBA", img.size, (5, 8, 8, int(225 * min((t - 5.2) / .25, 1))))
        img.alpha_composite(shade)
        label(img, (W / 2, 820), "Però ci sono", 90, INK, scale=pop(t, 5.3))
        label(img, (W / 2, 1010), "2.000 €", 250, GOLD, scale=pop(t, 5.55))
        label(img, (W / 2, 1200), "che forse non sai", 80, INK, scale=pop(t, 5.9))
    shake = max(0, 1 - abs(t - 5.62) / .18) * 18
    out = img.convert("RGB")
    if shake:
        out = out.transform(out.size, Image.Transform.AFFINE,
                            (1, 0, random.uniform(-shake, shake), 0, 1, random.uniform(-shake, shake)))
    return out


def soundtrack(path):
    """Tintinnio a ogni moneta che tocca, un colpo sordo su «TU?» e sulla cifra finale."""
    samples = [0.0] * int(RATE * DUR)

    def add(at, freqs, length, gain, decay):
        first = int(at * RATE)
        for i in range(int(length * RATE)):
            j = first + i
            if 0 <= j < len(samples):
                s = i / RATE
                samples[j] += gain * math.exp(-s * decay) * sum(math.sin(2 * math.pi * f * s) for f in freqs) / len(freqs)

    for start, _, y, _ in COINS:
        base = random.uniform(2300, 3300)
        add(start + fall_time(y), (base, base * 1.53, base * 2.31), .12, .22, 38)
    add(3.6, (90, 135), .4, .8, 9)
    add(5.55, (65, 98), .7, .9, 6)
    add(5.55, (1760, 2217, 2637), 1.2, .25, 3)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(32000 * math.tanh(v))) for v in samples))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    wav, video = OUT / "suono.wav", OUT / "gancio.mp4"
    soundtrack(wav)
    bg, back, front = background(), jar_layer(False), jar_layer(True)
    ff = subprocess.Popen(
        ["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
         "-r", str(FPS), "-i", "-", "-i", str(wav), "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-shortest", "-movflags", "+faststart", str(video)], stdin=subprocess.PIPE)
    keys = [int(FPS * s) for s in (0, 1.4, 2.7, 4.2, 6.6)]
    stills = []
    for i in range(int(DUR * FPS)):
        picture = frame(i / FPS, bg, back, front)
        if i in keys:
            stills.append(picture.resize((324, 576)))
        ff.stdin.write(picture.tobytes())
    ff.stdin.close()
    if ff.wait():
        sys.exit("ffmpeg non riuscito")
    sheet = Image.new("RGB", (334 * len(stills) + 10, 596), "#888888")
    for i, still in enumerate(stills):
        sheet.paste(still, (10 + 334 * i, 10))
    sheet.save(OUT / "provino.png")
    print(video)


if __name__ == "__main__":
    main()
