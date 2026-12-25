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
GROUND, SOFT, FAINT, WIDTH, HEIGHT, PERCENTILE, NEEDED = 0x0B0A09, 0xD6D4CE, 0xB8B6B0, 390, 844, 97, 4.5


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


# Glass buttons carry bright text on every kind; the kind shows as an accent wash under it.
BUTTON_TEXT = 0xF8F5EE
BUTTON_ACCENTS = {"ink": 0xF3F0E9, "brass": 0xD6B889, "loss": 0xF28D7C, "info": 0x8DB7F0}
GLASS_TABLE = ROOT / "Design" / "Surfaces" / "MBGlassTintTable.swift"
GLASS_KIT = ROOT / "Design" / "Surfaces" / "MBButtonGlass.swift"
AREAS = ROOT / "Design" / "Tokens" / "MBArea.swift"


def kit(name):
    return float(re.search(name + r" = ([0-9.]+)", GLASS_KIT.read_text()).group(1))


def button_worst(path, dim, tint_hex):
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
    under, tint, sheen = kit("underlayStrength"), kit("tintStrength"), kit("sheenStrength")
    px = px * (1 - dim) + rgb(GROUND) * dim
    px = px * (1 - under) + rgb(GROUND) * under
    px = px * (1 - tint) + rgb(tint_hex) * tint
    px = px * (1 - sheen) + 255 * sheen
    accent = kit("pressedAccentStrength")
    text = float(luminance(rgb(BUTTON_TEXT)))
    return {k: contrast(text, float(np.percentile(luminance(px * (1 - accent) + rgb(v) * accent), PERCENTILE))) for k, v in BUTTON_ACCENTS.items()}


def check_buttons(table):
    bad = 0
    tints = {k: int(v, 16) for k, v in re.findall(r'"(screen\.[a-z]+)":\s*0x([0-9A-Fa-f]+)', GLASS_TABLE.read_text())}
    for key, name in PICTURES.items():
        if key not in tints:
            print(f"{key}: no glass tint"); bad += 1; continue
        ratios = button_worst(ART / name, table[key], tints[key])
        low = min(ratios.values())
        bad += 0 if low >= NEEDED else 1
        print(f"{key}: button text worst {low:.2f}:1 ({min(ratios, key=ratios.get)}) tint {tints[key]:06X} {'ok' if low >= NEEDED else 'TOO BRIGHT'}")
    white = luminance(rgb(0xFFFFFF))
    for hexv in re.findall(r"Color\(hex: 0x([0-9A-Fa-f]{6})\)", re.search(r"var paperButton.*", AREAS.read_text()).group(0)) + re.findall(r"case \.[a-z]+: return Color\(hex: 0x([0-9A-Fa-f]{6})\)", AREAS.read_text().split("var wash")[1].split("var paperButton")[0]):
        lifted = rgb(int(hexv, 16)) * 0.92 * 0.82 + 255 * 0.18 * 0.5
        ratio = contrast(float(white), float(luminance(lifted)))
        bad += 0 if ratio >= NEEDED else 1
        print(f"paper button {hexv}: white text {ratio:.2f}:1 {'ok' if ratio >= NEEDED else 'TOO LIGHT'}")
    return bad


def check_phone():
    palette = (ROOT / "Design" / "Tokens" / "MBPhonePalette.swift").read_text()
    accents = (ROOT / "Design" / "Tokens" / "MBAccent.swift").read_text()

    def token(name):
        return rgb(int(re.search(name + r" = Color\(hex: 0x([0-9A-Fa-f]{6})", palette).group(1), 16))

    def strength(name):
        return float(re.search(r"static let " + name + r" = ([0-9.]+)", palette).group(1))

    ground, surface = token("phoneGround"), token("phoneSurface")
    inks = {"ink": token("phoneInk"), "soft ink": token("phoneInkSoft")}
    bad = 0
    for app, hexv in re.findall(r"case \.([A-Za-z]+): return MBAccent\(0x([0-9A-Fa-f]{6})", accents):
        accent = rgb(int(hexv, 16))
        card = ground * (1 - strength("surface")) + surface * strength("surface")
        surfaces = [ground * (1 - strength("topGlow")) + accent * strength("topGlow"), card]
        low = min(contrast(float(luminance(i)), float(luminance(b))) for i in inks.values() for b in surfaces)
        heart = surface * (1 - strength("tileGlow")) + accent * strength("tileGlow")
        low = min(low, contrast(float(luminance(inks["ink"])), float(luminance(heart))))
        low = min(low, contrast(float(luminance(accent)), float(luminance(surface))), contrast(float(luminance(ground)), float(luminance(accent))))
        bad += 0 if low >= NEEDED else 1
        print(f"phone {app}: worst {low:.2f}:1 {'ok' if low >= NEEDED else 'TOO LOW'}")
    return bad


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
    bad += check_buttons(table)
    bad += check_phone()
    sys.exit(1 if bad else 0)


main()
