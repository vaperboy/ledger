#!/usr/bin/env python3
"""Checks that every screen background, dimmed by its strength in MBBackgroundDim, keeps secondary and faint text at 4.5:1 or better."""
import pathlib, re, sys
import numpy as np
from PIL import Image, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2] / "App" / "Ledger"
ART = ROOT / "Resources" / "Content" / "art"
TABLE = ROOT / "Design" / "Surfaces" / "MBBackgroundDim.swift"
PICTURES = {
    "screen.default": "backdrop.screen.default.tall.jpg", "screen.fog": "backdrop.screen.fog.tall.jpg",
    "screen.brickloft": "backdrop.screen.brickloft.tall.jpg", "screen.citynight": "backdrop.screen.citynight.tall.jpg",
    "screen.library": "backdrop.screen.library.tall.jpg", "screen.tradingfloor": "backdrop.screen.tradingfloor.tall.jpg",
    "screen.dawn": "backdrop.screen.dawn.tall.jpg", "screen.sand": "backdrop.screen.sand.tall.jpg",
    "screen.harbour": "backdrop.screen.harbour.tall.jpg", "screen.yachtsunset": "backdrop.screen.yachtsunset.tall.jpg",
    "screen.velvetvault": "backdrop.backdrop.ev.heist.velvetvault.jpg", "screen.aurorapeaks": "backdrop.backdrop.ev.alpine.aurorapeaks.jpg",
}
GROUND, SOFT, FAINT, WIDTH, HEIGHT, PERCENTILE, NEEDED = 0x0B0A09, 0xC4C2BC, 0xA8A6A0, 390, 844, 97, 4.5


def rgb(h):
    return np.array([(h >> 16) & 255, (h >> 8) & 255, h & 255], dtype=float)


def luminance(px):
    c = px / 255.0
    lin = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return 0.2126 * lin[..., 0] + 0.7152 * lin[..., 1] + 0.0722 * lin[..., 2]


def contrast(a, b):
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)


def worst(path, dim):
    im = Image.open(path).convert("RGB")
    w, h = im.size
    ratio = WIDTH / HEIGHT
    if w / h > ratio:
        nw = int(h * ratio)
        im = im.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
    else:
        nh = int(w / ratio)
        im = im.crop((0, (h - nh) // 2, w, (h - nh) // 2 + nh))
    px = np.asarray(im.resize((WIDTH, HEIGHT)).filter(ImageFilter.BoxBlur(6)), dtype=float)
    y = np.percentile(luminance(px * (1 - dim) + rgb(GROUND) * dim), PERCENTILE)
    return min(contrast(float(luminance(rgb(SOFT))), float(y)), contrast(float(luminance(rgb(FAINT))), float(y)))


def main():
    table = {k: float(v) for k, v in re.findall(r'"(screen\.[a-z]+)":\s*([0-9.]+)', TABLE.read_text())}
    bad = 0
    for key, name in PICTURES.items():
        if key not in table:
            print(f"{key}: no dim strength in MBBackgroundDim"); bad += 1; continue
        ratio = worst(ART / name, table[key])
        ok = ratio >= NEEDED
        bad += 0 if ok else 1
        print(f"{key}: dim {table[key]:.2f} gives {ratio:.2f}:1 {'ok' if ok else 'TOO BRIGHT'}")
    sys.exit(1 if bad else 0)


main()
