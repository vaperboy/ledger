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
    "screen.velvetvault": "backdrop.backdrop.ev.heist.velvetvault.jpg", "screen.aurorapeaks": "backdrop.backdrop.ev.alpine.aurorapeaks.jpg",
    "screen.marblelobby": "ground.bank.webp",
    "screen.clayarches": "ground.airStay.webp",
    "screen.steelpanels": "ground.settings.webp",
    "screen.glassgallery": "ground.atlas.webp",
    "screen.lilacalcove": "ground.profile.webp",
    "screen.skylinewindows": "ground.market.webp",
    "screen.lampnook": "ground.inbox.webp",
    "screen.honeymarble": "ground.luxury.webp",
    "screen.shopstreet": "ground.store.webp",
    "screen.goldchamber": "ground.admin.webp",
    "screen.steelwarehouse": "ground.marketplace.webp",
    "screen.bluerotunda": "ground.home.webp",
    "screen.sunsetterrace": "ground.goals.webp",
    "screen.columnhall": "ground.rankings.webp",
}
SATURATION, VALUE = 0.80, 0.70


def tint(path):
    im = Image.open(path).convert("RGB").resize((96, 160))
    px = np.asarray(im, dtype=float) / 255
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
