#!/usr/bin/env python3
"""Derives one glass tint per wallpaper from its art and writes Design/Surfaces/MBGlassTintTable.swift."""
import colorsys, pathlib, re, sys
import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2] / "App" / "Ledger"
ART = ROOT / "Resources" / "Content" / "art"
OUT = ROOT / "Design" / "Surfaces" / "MBGlassTintTable.swift"
SOURCE = ROOT / "Design" / "Surfaces" / "MBBackgroundDim.swift"
FILES = {
    "screen.default": "backdrop.screen.default.tall.jpg", "screen.fog": "backdrop.screen.fog.tall.jpg",
    "screen.brickloft": "backdrop.screen.brickloft.tall.jpg", "screen.citynight": "backdrop.screen.citynight.tall.jpg",
    "screen.library": "backdrop.screen.library.tall.jpg", "screen.tradingfloor": "backdrop.screen.tradingfloor.tall.jpg",
    "screen.dawn": "backdrop.screen.dawn.tall.jpg", "screen.sand": "backdrop.screen.sand.tall.jpg",
    "screen.harbour": "backdrop.screen.harbour.tall.jpg", "screen.yachtsunset": "backdrop.screen.yachtsunset.tall.jpg",
    "screen.velvetvault": "backdrop.screen.velvetvault.tall.jpg", "screen.aurorapeaks": "backdrop.screen.aurorapeaks.tall.jpg",
    "screen.marblelobby": "backdrop.screen.marblelobby.tall.jpg",
    "screen.clayarches": "backdrop.screen.clayarches.tall.jpg",
    "screen.steelpanels": "backdrop.screen.steelpanels.tall.jpg",
    "screen.glassgallery": "backdrop.screen.glassgallery.tall.jpg",
    "screen.lilacalcove": "backdrop.screen.lilacalcove.tall.jpg",
    "screen.skylinewindows": "backdrop.screen.skylinewindows.tall.jpg",
    "screen.lampnook": "backdrop.screen.lampnook.tall.jpg",
    "screen.honeymarble": "backdrop.screen.honeymarble.tall.jpg",
    "screen.shopstreet": "backdrop.screen.shopstreet.tall.jpg",
    "screen.goldchamber": "backdrop.screen.goldchamber.tall.jpg",
    "screen.steelwarehouse": "backdrop.screen.steelwarehouse.tall.jpg",
    "screen.bluerotunda": "backdrop.screen.bluerotunda.tall.jpg",
    "screen.sunsetterrace": "backdrop.screen.sunsetterrace.tall.jpg",
    "screen.columnhall": "backdrop.screen.columnhall.tall.jpg",
}
SATURATION, VALUE = 0.80, 0.70
GREY_CHROMA, GREY_HUE, GREY_SATURATION = 0.025, 0.58, 0.32


def tint(path):
    im = Image.open(path).convert("RGB").resize((96, 160))
    px = np.asarray(im, dtype=float) / 255
    if (px.max(axis=2) - px.min(axis=2)).mean() < GREY_CHROMA:
        return GREY_HUE, GREY_SATURATION
    hsv = np.array([colorsys.rgb_to_hsv(*p) for p in px.reshape(-1, 3)])
    weight = hsv[:, 1] * hsv[:, 2]
    if weight.sum() < 1e-6:
        return 0.09, 0.16
    angle = 2 * np.pi * hsv[:, 0]
    hue = (np.arctan2((np.sin(angle) * weight).sum(), (np.cos(angle) * weight).sum()) / (2 * np.pi)) % 1.0
    mean_sat = float((hsv[:, 1] * weight).sum() / weight.sum())
    return float(hue), min(SATURATION, 0.18 + mean_sat * 0.9)


def main():
    rows = []
    for key, name in FILES.items():
        hue, sat = tint(ART / name)
        r, g, b = colorsys.hsv_to_rgb(hue, sat, VALUE)
        rows.append(f'        "{key}": 0x{int(r * 255):02X}{int(g * 255):02X}{int(b * 255):02X},')
    OUT.write_text("import Foundation\n\nenum MBGlassTintTable {\n    static let hex: [String: UInt32] = [\n" + "\n".join(rows) + "\n    ]\n}\n")
    print("\n".join(rows))


main()
