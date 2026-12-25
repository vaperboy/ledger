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
GROUND, SOFT, FAINT, WIDTH, HEIGHT, PERCENTILE, NEEDED = 0x0B0A09, 0xD6D4CE, 0xB8B6B0, 390, 844, 97, 4.5


def rgb(h):
    return np.array([(h >> 16) & 255, (h >> 8) & 255, h & 255], dtype=float)


def luminance(px):
    c = px / 255.0
    lin = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return 0.2126 * lin[..., 0] + 0.7152 * lin[..., 1] + 0.0722 * lin[..., 2]


def contrast(a, b):
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)


def framed(path):
    im = Image.open(path).convert("RGB")
    w, h = im.size
    ratio = WIDTH / HEIGHT
    if w / h > ratio:
        nw = int(h * ratio)
        im = im.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
    else:
        nh = int(w / ratio)
        im = im.crop((0, (h - nh) // 2, w, (h - nh) // 2 + nh))
    return np.asarray(im.resize((WIDTH, HEIGHT)).filter(ImageFilter.BoxBlur(6)), dtype=float)


def worst(path, dim):
    px = framed(path)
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
    px = framed(path)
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


def phone_looks():
    looks = {}
    source = (ROOT / "Design" / "Tokens" / "MBAppLook.swift").read_text()
    for part in re.split(r"(?m)^    (?=static let |var panel)", source):
        head = re.match(r"static let (\w+)(?:: MBAppLook)? = (MBAppLook\(|\{)", part)
        if not head:
            continue
        name, derived = head.group(1), head.group(2) == "{"
        if derived:
            look = dict(looks[re.search(r"var look: MBAppLook = \.(\w+)", part).group(1)])
            field = r"look\.(\w+) = "
        else:
            look = {"glows": "glows: true" in part, "picture": None}
            field = r"(\w+): "
        for key, hexv, opacity in re.findall(field + r"Color\(hex: 0x([0-9A-Fa-f]{6})(?:, opacity: ([0-9.]+))?\)", part):
            look[key] = (rgb(int(hexv, 16)), float(opacity or 1))
        picture = re.search(("look\\.picture = " if derived else "picture: ") + r'"([^"]+)"', part)
        if picture:
            look["picture"] = picture.group(1)
        looks[name] = look
    return looks


def over(paint, under):
    colour, alpha = paint
    return under * (1 - alpha) + colour * alpha


def check_phone():
    palette = (ROOT / "Design" / "Tokens" / "MBPhonePalette.swift").read_text()
    glow = float(re.search(r"static let topGlow = ([0-9.]+)", palette).group(1))
    homes = (ROOT / "Design" / "Navigation" / "NavigationHomes.swift").read_text()
    apps = re.findall(r"case \.\w+: return \.(\w+)", (ROOT / "Design" / "Tokens" / "MBAppLook.swift").read_text().split("var look: MBAppLook {")[1])
    draws_pictures = "return .picture(.file(picture))" in homes
    looks = phone_looks()
    listed = re.findall(r"\.(\w+)", re.search(r"static let all: \[MBAppLook\] = \[(.*)\]", (ROOT / "Design" / "Tokens" / "MBAppLook.swift").read_text()).group(1))
    bad = 0
    for name in listed:
        look = looks[name]
        ground = look["ground"][0]
        grounds = {"ground": ground}
        if look["glows"]:
            grounds["glow"] = over((look["accent"][0], glow), ground)
        if draws_pictures and name in apps and look["picture"]:
            grounds["picture " + look["picture"]] = framed(ART / (look["picture"] + ".webp"))
        pairs = []
        for where, under in grounds.items():
            card = over(look["surface"], under)
            for ink in ("ink", "inkSoft"):
                pairs.append((ratio_on(look[ink], under), f"{ink} on {where}"))
                pairs.append((ratio_on(look[ink], card), f"{ink} on card over {where}"))
            pairs.append((ratio_on(look["ink"], over(look["selected"], card)), f"ink on selected over {where}"))
            pairs.append((ratio_on(look["accent"], card), f"accent on card over {where}"))
        pairs.append((ratio_on(look["onAccent"], look["accent"][0]), "onAccent on accent"))
        low, pair = min(pairs)
        bad += 0 if low >= NEEDED else 1
        print(f"phone {name}: worst {low:.2f}:1 ({pair}) {'ok' if low >= NEEDED else 'TOO LOW'}")
    return bad


def ratio_on(paint, under):
    text = luminance(over(paint, under))
    back = luminance(under)
    worst_back = np.percentile(back, PERCENTILE) if back.ndim else back
    worst_text = np.percentile(text, PERCENTILE) if text.ndim else text
    return contrast(float(worst_text), float(worst_back))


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
