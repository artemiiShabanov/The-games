#!/usr/bin/env python3
"""Картинка запуска Studio Running (2026-12-07): логотип шрифтом Nunito 900 с красной лампой на
месте точки над «ı», на бумажном фоне оболочки. Движок показывает её вместо логотипа Godot, пока
грузится; дальше её подхватывает заставка меню с тем же логотипом. Пишет
`thegames/boot_splash.png`.

    python3 tools/boot_splash.py [--preview out.png]
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "thegames")
FONT = os.path.join(ROOT, "assets", "fonts", "nunito", "Nunito-Variable.ttf")
BG = (0xF4, 0xF1, 0xEC)
INK = (0x1C, 0x1B, 0x19)
ACCENT = (0xCB, 0x2F, 0x43)
SIZE = (900, 520)
FONT_SIZE = 168
SS = 3  # сглаживание: рисуем крупнее и уменьшаем
# Доли кегля, как в `GameLogo`: шаг строк, подъём и радиус точки, сжатие букв.
LINE_STEP = 1.06
DOT_RISE = 0.672
DOT_RADIUS = 0.117
TRACKING = -0.031
TOP = "Studio"
BOTTOM = "Runnıng"
DOT_INDEX = 4


def line_width(d: ImageDraw.ImageDraw, font: ImageFont.FreeTypeFont, text: str, track: float) -> float:
    return sum(d.textlength(ch, font=font) + track for ch in text)


def draw_line(d: ImageDraw.ImageDraw, font: ImageFont.FreeTypeFont, text: str, x: float, base: float,
              track: float) -> None:
    for ch in text:
        d.text((x, base), ch, font=font, fill=INK, anchor="ls")
        x += d.textlength(ch, font=font) + track


def draw() -> Image.Image:
    w, h = SIZE[0] * SS, SIZE[1] * SS
    fs = FONT_SIZE * SS
    img = Image.new("RGB", (w, h), BG)
    d = ImageDraw.Draw(img)
    font = ImageFont.truetype(FONT, fs)
    font.set_variation_by_axes([900])
    track = TRACKING * fs
    width = max(line_width(d, font, TOP, track), line_width(d, font, BOTTOM, track))
    ascent, _ = font.getmetrics()
    block = fs * (1.0 + LINE_STEP)
    x0 = (w - width) / 2
    base1 = (h - block) / 2 + ascent * 0.86
    base2 = base1 + fs * LINE_STEP
    draw_line(d, font, TOP, x0, base1, track)
    draw_line(d, font, BOTTOM, x0, base2, track)
    before = line_width(d, font, BOTTOM[:DOT_INDEX], track)
    glyph = d.textlength(BOTTOM[DOT_INDEX], font=font)
    cx = x0 + before + glyph / 2
    cy = base2 - fs * DOT_RISE
    r = fs * DOT_RADIUS
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=ACCENT)
    return img.resize(SIZE, Image.LANCZOS)


def main() -> None:
    img = draw()
    img.save(os.path.join(ROOT, "boot_splash.png"))
    if "--preview" in sys.argv:
        img.save(sys.argv[sys.argv.index("--preview") + 1])


if __name__ == "__main__":
    main()
