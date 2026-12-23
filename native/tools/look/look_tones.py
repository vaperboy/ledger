#!/usr/bin/env python3
import colorsys
import glob
import json
import os
import sys

from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
ART = os.path.join(ROOT, "App", "Ledger", "Resources", "Content", "art")
CONTENT = os.path.join(ROOT, "Engine", "Sources", "Simulation", "Resources", "Content")
OUT = os.path.join(ROOT, "App", "Ledger", "Resources", "Content", "look-tones.json")

DARK_ACCENTS = {"gold": "F2C14E", "coral": "FF8A75", "mint": "6FE0B0", "sky": "8DC4FF", "violet": "BBA7FF", "rose": "FF9CC4"}
LIGHT_ACCENTS = {"gold": "8A5A00", "coral": "B93A28", "mint": "0B6E55", "sky": "1F5FA8", "violet": "5B46B8", "rose": "A82E66"}
SCRIM = (6, 9, 18)
SCRIM_TARGET = 0.165
LIGHT_ABOVE = 0.2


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


def family(ps):
    bins = [0.0] * 36
    for p in ps:
        h, s, v = colorsys.rgb_to_hsv(p[0] / 255, p[1] / 255, p[2] / 255)
        if s > 0.35 and v > 0.35:
            bins[int(h * 36) % 36] += s * v * v
    if sum(bins) < len(ps) * 0.04:
        return "gold"
    best = max(range(36), key=lambda i: bins[i - 1] + bins[i] + bins[(i + 1) % 36])
    hue = best * 10 + 5
    if hue < 15 or hue >= 345:
        return "coral"
    if hue < 65:
        return "gold"
    if hue < 170:
        return "mint"
    if hue < 250:
        return "sky"
    if hue < 295:
        return "violet"
    return "rose"


def tone(item, art):
    im = filled(picture(item, art))
    top = sorted(pixels(im, 0.0, 0.34), key=luminance)
    low = sorted(pixels(im, 0.45, 1.0), key=luminance)
    everything = pixels(im, 0.0, 1.0)
    bright = at(top, 0.96)
    light = sum(luminance(p) for p in top) / len(top) > LIGHT_ABOVE
    name = family(everything)
    if light and name == "gold":
        name = "coral"
    return {
        "dark": not light,
        "scrim": scrim_for(bright),
        "bright": hexed(bright),
        "low": hexed(at(low, 0.02)),
        "high": hexed(at(low, 0.98)),
        "floor": hexed(mean(pixels(im, 0.82, 1.0))),
        "accent": (LIGHT_ACCENTS if light else DARK_ACCENTS)[name],
    }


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
