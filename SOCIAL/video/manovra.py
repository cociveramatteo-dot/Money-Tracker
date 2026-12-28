#!/usr/bin/env python3
"""Video verticale 1080x1920 sulla manovra 2027: solo testo e numeri animati, senza riprese e senza audio.
Uso: python3 SOCIAL/video/manovra.py [--approvata]   (--approvata dopo il voto del Senato)
Numeri: testo approvato dalla Camera il 22/12/2026 (Ticonsiglio, Fiscomania)."""
import subprocess, sys
from functools import lru_cache
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

SOCIAL = Path(__file__).resolve().parents[1]
FONTS = SOCIAL / "landing/fonts"
OUT = SOCIAL / "clip-social/post-25/pronto"
W, H, FPS = 1080, 1920, 30
BG, INK, SOFT = "#131716", "#FFFFFF", "#A9B3AF"
GREEN, AMBER, RED = "#5FD39B", "#FFB35C", "#F4695C"
LEFT = 90
STATO = ("Legge di Bilancio 2027 approvata" if "--approvata" in sys.argv
         else "Testo approvato dalla Camera · manca il Senato")


@lru_cache
def font(size, bold=True):
    return ImageFont.truetype(str(FONTS / ("SpaceGrotesk-Bold.ttf" if bold else "Inter_18pt-Regular.ttf")), size)


# Ogni riga: (testo, dimensione, colore, grassetto, spazio sopra, ritardo in secondi)
SCENES = [
    (3.4, [("Taglio Irpef 2027", 84, INK, True, 0, 0),
           ("Guadagni meno di 50.000 €?", 58, SOFT, False, 50, .2),
           ("0 €", 340, RED, True, 40, .7),
           ("Ma 3 cose possono riguardarti", 54, INK, True, 70, 1.8)]),
    (5.2, [("1 · Meno di 31 anni", 52, AMBER, True, 0, 0),
           ("2.000 €", 230, GREEN, True, 30, .3),
           ("di benefit aziendali senza tasse", 56, INK, True, 10, .7),
           ("Anche rimborsi di affitto e bollette.", 46, SOFT, False, 50, 1.4),
           ("Solo se l'azienda li dà: chiedi.", 50, INK, True, 60, 2.4)]),
    (5.6, [("2 · Primo posto fisso", 52, AMBER, True, 0, 0),
           ("70%", 280, GREEN, True, 30, .3),
           ("Nel 2027 paghi l'Irpef solo su", 52, INK, True, 10, .7),
           ("questa parte del reddito.", 52, INK, True, 0, .7),
           ("Meno di 30 anni all'assunzione, privato,", 44, SOFT, False, 60, 1.8),
           ("primo indeterminato nel 2026 o 2027,", 44, SOFT, False, 8, 1.8),
           ("redditi fino a 40.000 €.", 44, SOFT, False, 8, 1.8)]),
    (5.6, [("3 · Affitto sotto i 36 anni", 52, AMBER, True, 0, 0),
           ("10% → 1%", 180, GREEN, True, 40, .3),
           ("la tassa del proprietario", 56, INK, True, 30, .7),
           ("Contratto nuovo nel 2027, a canone", 44, SOFT, False, 60, 1.5),
           ("concordato, nei Comuni ora al 10%.", 44, SOFT, False, 8, 1.5),
           ("Usalo per trattare l'affitto.", 50, INK, True, 60, 2.6)]),
    (5.0, [("Da salvare", 96, INK, True, 0, 0),
           ("→  Chiedi i benefit in azienda", 52, INK, True, 90, .4),
           ("→  Controlla il tuo primo contratto", 52, INK, True, 50, .9),
           ("→  Proponi il canone concordato", 52, INK, True, 50, 1.4),
           ("Mandalo a chi sta cercando casa.", 52, AMBER, True, 120, 2.4)]),
    (3.6, [("E a fine mese,", 76, INK, True, 0, 0),
           ("quanto ti resta?", 76, GREEN, True, 0, .2),
           ("Bucktrail", 120, INK, True, 320, .8),
           ("Gratis al lancio · iPhone e Android", 46, SOFT, False, 30, 1.1),
           ("Lista d'attesa: bucktrailapp.com", 46, SOFT, False, 14, 1.1)]),
]


def ease(t):
    t = min(max(t, 0), 1)
    return 1 - (1 - t) ** 3


def trail(draw, y, progress):
    """Il sentiero: tratto pieno fino a oggi, poi punti."""
    pts = [(LEFT, y), (260, y + 10), (360, y + 55), (520, y + 60), (640, y + 85), (780, y + 80), (990, y + 130)]
    limit = LEFT + (990 - LEFT) * progress
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        for i in range(40):
            x, yy = x0 + (x1 - x0) * i / 40, y0 + (y1 - y0) * i / 40
            if x > limit:
                return
            solid = x < 640
            if solid or i % 8 < 3:
                draw.ellipse((x - 6, yy - 6, x + 6, yy + 6), fill=GREEN if solid else AMBER)


def frame(index, t, total_t):
    duration, lines = SCENES[index]
    img = Image.new("RGB", (W, H), BG)
    block = sum(size * 1.2 + gap for _, size, _, _, gap, _ in lines)
    y = (H - block) / 2 - 40
    out = ease((duration - t) / .25) if index < len(SCENES) - 1 else 1
    for text, size, color, bold, gap, delay in lines:
        y += gap
        a = ease((t - delay) / .35) * out
        if index == 0 and delay == 0:  # il gancio si legge dal primo fotogramma
            a = out
        if a > 0:
            f = font(size, bold)
            width = f.getlength(text)
            assert width <= W - 2 * LEFT + 40, f"riga troppo larga: {text} ({width})"
            layer = Image.new("RGBA", (W, int(size * 1.5)), (0, 0, 0, 0))
            ImageDraw.Draw(layer).text((LEFT, 0), text, font=f, fill=color)
            if a < 1:
                layer.putalpha(layer.getchannel("A").point(lambda v: int(v * a)))
            img.paste(layer, (0, int(y + (1 - a) * 30)), layer)
        y += size * 1.2
    draw = ImageDraw.Draw(img)
    if index == len(SCENES) - 1:
        trail(draw, 820, ease((t - .5) / 1.6))
    draw.rounded_rectangle((LEFT, 190, W - LEFT, 198), 4, fill="#2B3230")
    draw.rounded_rectangle((LEFT, 190, LEFT + max(8, (W - 2 * LEFT) * total_t), 198), 4, fill=GREEN)
    draw.text((LEFT, 1600), STATO, font=font(30, False), fill="#6F7A76")
    return img


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    video = OUT / "video.mp4"
    total = sum(d for d, _ in SCENES)
    ff = subprocess.Popen(
        ["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
         "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p",
         "-movflags", "+faststart", str(video)], stdin=subprocess.PIPE)
    done = 0
    stills = []
    for index, (duration, _) in enumerate(SCENES):
        n = round(duration * FPS)
        for i in range(n):
            ff.stdin.write(frame(index, i / FPS, (done + i / FPS) / total).tobytes())
        stills.append(frame(index, duration - .4, (done + duration) / total))
        done += duration
    ff.stdin.close()
    if ff.wait():
        sys.exit("ffmpeg non riuscito")
    sheet = Image.new("RGB", (360 * 3 + 40, 640 * 2 + 30), "#888888")
    for i, still in enumerate(stills):
        sheet.paste(still.resize((360, 640)), (10 + 370 * (i % 3), 10 + 650 * (i // 3)))
    sheet.save(OUT.parent / "provino.png")
    frame(0, 2.5, 0).save(OUT / "copertina.png")
    print(f"{video}  {total:.1f} s")


if __name__ == "__main__":
    main()
