#!/usr/bin/env python3
import glob
import json
import math
import os
import sys

from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
ART = os.path.join(ROOT, "App", "Ledger", "Resources", "Content", "art")
CONTENT = os.path.join(ROOT, "Engine", "Sources", "Simulation", "Resources", "Content")
OUT = os.path.join(ROOT, "App", "Ledger", "Resources", "Content", "look-tones.json")

SCRIM = (6, 9, 18)
SCRIM_TARGET = 0.165
LIGHT_ABOVE = 0.2
READABLE = 4.6
PANEL_ALPHA = {True: 0.93, False: 0.95}
BLOCK_WORDS = ((0x1B, 0x1A, 0x22), (0x0E, 0x6A, 0x3C), (0xA3, 0x20, 0x1A))

HAND = {
    "screen.aurorapeaks": (False, "E0EEFC", "14619E", "6B3FA0"),
    "screen.bluerotunda": (True, "1F1C55", "AFB2FF", "F2C97D"),
    "screen.brickloft": (False, "F7EADB", "A2401F", "3F6B55"),
    "screen.citynight": (True, "20335C", "FFB03A", "9CC4FF"),
    "screen.clayarches": (True, "552718", "FFA484", "F4D7A6"),
    "screen.columnhall": (True, "151413", "E9DDC0", "A8B8A0"),
    "screen.dawn": (False, "FCE0E4", "A3245F", "8A5200"),
    "screen.default": (True, "0D1730", "F2C14E", "8DC4FF"),
    "screen.fog": (True, "1C3A22", "BEE089", "E9D8A6"),
    "screen.glassgallery": (True, "06356E", "7FDBFF", "C9B8FF"),
    "screen.goldchamber": (True, "2B2206", "FFD452", "E7C79A"),
    "screen.harbour": (True, "05363A", "FFA25C", "8FE3D4"),
    "screen.honeymarble": (True, "5A3608", "FFE09A", "FFC2A1"),
    "screen.lampnook": (True, "28130E", "FFAD80", "D9C98F"),
    "screen.library": (True, "3D2B20", "D9C27A", "9FD0B0"),
    "screen.lilacalcove": (True, "3B2151", "DDB4FF", "FFB3D1"),
    "screen.marblelobby": (True, "2C4766", "CFE4FA", "F1D3A0"),
    "screen.sand": (False, "F1D9A8", "6E4000", "0B5E66"),
    "screen.shopstreet": (True, "2B2838", "FFD86B", "FF9C9C"),
    "screen.skylinewindows": (True, "0B525E", "8DF5E4", "C4DBFF"),
    "screen.steelpanels": (True, "303236", "DCE6F2", "9AD0FF"),
    "screen.steelwarehouse": (True, "2A3B3A", "6FE8B4", "B8D8D0"),
    "screen.sunsetterrace": (True, "3B3A0E", "FF9DB0", "F2D272"),
    "screen.tradingfloor": (True, "18222C", "4FE39A", "79B8FF"),
    "screen.velvetvault": (True, "4C0A1F", "F6D08C", "FF9EB0"),
    "screen.yachtsunset": (True, "55213F", "FFAE4A", "FFC7D9"),
}


def linear(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def luminance(p):
    return 0.2126 * linear(p[0]) + 0.7152 * linear(p[1]) + 0.0722 * linear(p[2])


def backgrounds():
    found = {}

    def walk(o):
        if isinstance(o, dict):
            if o.get("kind") == "screenBackground" and o.get("id"):
                found.setdefault(o["id"], o.get("art") or "")
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)

    for path in sorted(glob.glob(os.path.join(CONTENT, "*", "*.json"))):
        with open(path) as f:
            walk(json.load(f))
    return found


def picture(item, art):
    stems = ["backdrop." + item]
    if art:
        stems += [art, "backdrop." + art]
    for stem in [s + ".tall" for s in stems] + stems:
        for ext in ("webp", "png", "jpg", "jpeg"):
            path = os.path.join(ART, stem + "." + ext)
            if os.path.exists(path):
                return path
    sys.exit("no picture for " + item)


def filled(path, width=78, height=169):
    im = Image.open(path).convert("RGB")
    scale = max(width / im.width, height / im.height)
    im = im.resize((max(width, round(im.width * scale)), max(height, round(im.height * scale))), Image.LANCZOS)
    left = (im.width - width) // 2
    top = (im.height - height) // 2
    return im.crop((left, top, left + width, top + height))


def pixels(im, start, end):
    band = im.crop((0, int(im.height * start), im.width, int(im.height * end)))
    return [band.getpixel((x, y)) for y in range(band.height) for x in range(band.width)]


def at(sorted_pixels, share):
    return sorted_pixels[min(len(sorted_pixels) - 1, int(len(sorted_pixels) * share))]


def mean(ps):
    return tuple(round(sum(p[i] for p in ps) / len(ps)) for i in range(3))


def hexed(p):
    return "%02X%02X%02X" % p


def scrim_for(bright):
    alpha = 0.34
    while alpha < 0.86:
        mixed = tuple(SCRIM[i] * alpha + bright[i] * (1 - alpha) for i in range(3))
        if luminance(mixed) <= SCRIM_TARGET:
            break
        alpha += 0.01
    return round(alpha, 2)


def oklab(rgb):
    r, g, b = (linear(c) for c in rgb)
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


def from_oklab(lab):
    L, a, b = lab
    l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s = (L - 0.0894841775 * a - 1.2914855480 * b) ** 3

    def encode(c):
        c = min(1.0, max(0.0, c))
        c = 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055
        return round(c * 255)

    return (encode(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
            encode(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
            encode(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))


def lch(lightness, chroma, hue):
    return from_oklab((lightness, chroma * math.cos(hue), chroma * math.sin(hue)))


def hue_of(rgb):
    _, a, b = oklab(rgb)
    return math.atan2(b, a)


def unhex(text):
    return tuple(int(text[i:i + 2], 16) for i in (0, 2, 4))


def mixed(top, under, alpha):
    return tuple(round(top[i] * alpha + under[i] * (1 - alpha)) for i in range(3))


def contrast(one, two):
    a, b = luminance(one), luminance(two)
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)


def readable(colour, backs, lighter):
    L, a, b = oklab(colour)
    out = colour
    while min(contrast(out, back) for back in backs) < READABLE and 0.02 < L < 0.99:
        L += 0.01 if lighter else -0.01
        out = from_oklab((L, a, b))
    return out


def automatic(im):
    colours = pixels(im, 0.0, 1.0)
    average = mean(colours)
    hue = hue_of(average)
    dark = luminance(average) <= LIGHT_ABOVE
    panel = lch(0.28, 0.07, hue) if dark else lch(0.94, 0.03, hue)
    accent = lch(0.82, 0.12, hue + 2.4) if dark else lch(0.48, 0.13, hue + 2.4)
    second = lch(0.85, 0.08, hue - 1.6) if dark else lch(0.45, 0.09, hue - 1.6)
    return dark, hexed(panel), hexed(accent), hexed(second)


def palette(choice, low, high):
    dark, panel_hex, accent_hex, second_hex = choice
    panel = unhex(panel_hex)
    hue = hue_of(panel)
    L, a, b = oklab(panel)
    tile = from_oklab((L + 0.06, a, b)) if dark else mixed((255, 255, 255), panel, 0.62)
    line = mixed((255, 255, 255), panel, 0.17) if dark else mixed((0, 0, 0), panel, 0.13)
    alpha = PANEL_ALPHA[dark]
    backs = [mixed(panel, low, alpha), mixed(panel, high, alpha), tile]
    ink = readable(lch(0.965, 0.012, hue) if dark else lch(0.25, 0.04, hue), backs, dark)
    soft = readable(lch(0.83, 0.035, hue) if dark else lch(0.44, 0.05, hue), backs, dark)
    accent = readable(unhex(accent_hex), backs, dark)
    second = readable(unhex(second_hex), backs, dark)
    gain = readable(unhex("7FE0A8" if dark else "0E7443"), backs, dark)
    loss = readable(unhex("FF9C8F" if dark else "B3261E"), backs, dark)
    on_button = readable(lch(0.22, 0.04, hue_of(accent)) if dark else (255, 255, 255), [accent], not dark)
    third = readable(lch(oklab(accent)[0], 0.11, hue_of(accent) + 2.5), backs, dark)
    blocks = [readable(lch(light, 0.075, hue_of(colour)), BLOCK_WORDS, True)
              for light, colour in ((0.91, accent), (0.84, second), (0.91, third), (0.84, panel))]
    return {
        "panel": hexed(panel), "alpha": alpha, "tile": hexed(tile), "line": hexed(line), "accent": hexed(accent), "second": hexed(second),
        "ink": hexed(ink), "soft": hexed(soft), "gain": hexed(gain), "loss": hexed(loss), "button": hexed(accent), "buttonInk": hexed(on_button),
        "chart": [hexed(accent), hexed(second), hexed(third), hexed(soft)],
        "blocks": [hexed(block) for block in blocks],
    }


def tone(item, art):
    im = filled(picture(item, art))
    top = sorted(pixels(im, 0.0, 0.34), key=luminance)
    low = sorted(pixels(im, 0.45, 1.0), key=luminance)
    bright = at(top, 0.96)
    choice = HAND.get(item) or automatic(im)
    darkest, lightest = at(low, 0.02), at(low, 0.98)
    row = {
        "dark": choice[0],
        "scrim": scrim_for(bright),
        "bright": hexed(bright),
        "low": hexed(darkest),
        "high": hexed(lightest),
        "floor": hexed(mean(pixels(im, 0.82, 1.0))),
    }
    row.update(palette(choice, darkest, lightest))
    return row


def main():
    out = {item: tone(item, art) for item, art in sorted(backgrounds().items())}
    text = "{\n" + ",\n".join('  "%s": %s' % (k, json.dumps(v)) for k, v in out.items()) + "\n}\n"
    if "--check" in sys.argv:
        with open(OUT) as f:
            sys.exit(0 if f.read() == text else "look-tones.json is stale")
    with open(OUT, "w") as f:
        f.write(text)
    print(len(out), "backgrounds")


if __name__ == "__main__":
    main()
