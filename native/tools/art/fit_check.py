#!/usr/bin/env python3
import json
import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[2] / "App" / "Ledger" / "Resources"
ART = ROOT / "Content" / "art"
TROPHIES = ROOT / "art" / "cells" / "trophies"
INSETS = ROOT / "Content" / "plate_insets.json"

CANVAS = {
    "avatar": (512, 563), "logo": (512, 512), "namePlate": (512, 512), "tradePlate": (768, 384),
    "flair": (512, 512), "badge": (256, 256), "artifact": (512, 512), "card": (768, 480),
    "trophy": (384, 384),
}
CUT = {"logo", "namePlate", "tradePlate", "flair", "badge", "artifact", "trophy"}
FULL_BLEED = {"card", "backdrop", "theme"}
CENTRE = {"logo": 0.012, "namePlate": 0.012, "tradePlate": 0.012, "artifact": 0.03, "flair": 0.03, "badge": 0.03, "trophy": 0.012}
SPAN = {"logo": (0.82, 0.92), "namePlate": (0.60, 0.88), "tradePlate": (0.55, 0.93), "trophy": (0.86, 0.92)}
HALO_LIMIT = 0.06
STRAY_LIMIT = 0.002
FLAT_HAIR_LIMIT = 0.12
SHAVED = {"avatar.hair.bald", "avatar.hair.mohawk"}
NO_HALO = {
    "artifact.s2.lux.blackpearl", "artifact.s2.lux.tiara", "namePlate.gold.plate.pewter", "tradePlate.gold.trade.pewter",
    "logo.bridge", "logo.tower", "logo.triangle", "logo.dragon",
}


def kind_of(path):
    stem = path.stem
    if path.parent == TROPHIES:
        return "trophy"
    if stem.startswith("artifact.card."):
        return "card"
    return stem.split(".")[0]


def box(mask):
    ys, xs = np.where(mask)
    if len(ys) == 0:
        return None
    return xs.min(), ys.min(), xs.max() + 1, ys.max() + 1


def blur(values, radius):
    side = 2 * radius + 1
    padded = np.pad(values.astype(np.float64), radius + 1, mode="edge")
    total = padded.cumsum(0).cumsum(1)
    window = total[side:, side:] - total[:-side, side:] - total[side:, :-side] + total[:-side, :-side]
    return window[:values.shape[0], :values.shape[1]] / (side * side)


def halo_share(rgb, alpha):
    opaque = alpha > 40
    near_clear = np.asarray(Image.fromarray((~opaque * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))) > 0
    rim = opaque & near_clear
    if rim.sum() < 50:
        return 0.0
    inner = (alpha > 220) & ~near_clear
    lum = rgb.mean(-1)
    chroma = rgb.max(-1) - rgb.min(-1)
    weight = blur(inner, 6)
    inside = blur(lum * inner, 6) / np.maximum(weight, 1e-3)
    pale = rim & (lum > 170) & (chroma < 24) & (weight > 0.02) & (lum - inside > 70)
    return float(pale.sum()) / float(rim.sum())


def stray_share(alpha):
    seen = (alpha > 24).astype(np.float32)
    total = seen.sum()
    if total == 0:
        return 0.0
    lonely = (seen > 0) & (blur(seen, 4) < 0.12)
    return float(lonely.sum()) / float(total)


def flat_share(rgb, alpha):
    lum = rgb.mean(-1)
    spread = np.sqrt(np.maximum(blur(lum * lum, 2) - blur(lum, 2) ** 2, 0))
    rows = np.arange(alpha.shape[0])[:, None]
    columns = np.arange(alpha.shape[1])[None, :]
    hairline = (alpha > 220) & (blur((alpha < 40).astype(np.float32), 7) > 0.01)
    hairline &= (rows > 150) & (rows < 330) & (np.abs(columns - 256) < 75)
    if hairline.sum() < 500:
        return 0.0
    return float((hairline & (spread < 3)).sum()) / float(hairline.sum())


def check(path):
    path = Path(path)
    kind = kind_of(path)
    stem = path.stem
    image = Image.open(path)
    faults = []
    if kind in CANVAS and image.size != CANVAS[kind]:
        faults.append(f"canvas {image.size[0]}x{image.size[1]}, expected {CANVAS[kind][0]}x{CANVAS[kind][1]}")
        return path.name, faults
    if kind in FULL_BLEED:
        if image.mode in ("RGBA", "LA", "P") and np.asarray(image.convert("RGBA"))[..., 3].min() < 250:
            faults.append("full picture has see-through pixels")
        return path.name, faults
    if kind not in CUT and kind != "avatar":
        return path.name, faults
    data = np.asarray(image.convert("RGBA")).astype(np.float32)
    rgb, alpha = data[..., :3], data[..., 3]
    height, width = alpha.shape
    if kind == "avatar":
        part = stem.split(".")[1]
        if part == "base":
            tips = alpha[:450].copy()
            tips[:, 136:376] = 0
            if (tips > 40).sum() > 40:
                faults.append("bare shoulder tips show past outfits")
        elif part == "body" and not stem.endswith(".back"):
            if (alpha[:328, 240:272] > 128).sum() > 40:
                faults.append("collar covers the chin")
        elif part == "hair" and not stem.endswith(".back") and stem not in SHAVED:
            share = flat_share(rgb, alpha)
            if share > FLAT_HAIR_LIMIT:
                faults.append(f"flat untextured hairline {share:.0%}")
        return path.name, faults
    corners = [alpha[0, 0], alpha[0, -1], alpha[-1, 0], alpha[-1, -1]]
    if max(corners) > 8:
        faults.append("background is not transparent")
    if stem not in NO_HALO and kind != "trophy":
        share = halo_share(rgb, alpha)
        if share > HALO_LIMIT:
            faults.append(f"pale fringe on {share:.0%} of the edge")
    share = stray_share(alpha)
    if share > STRAY_LIMIT:
        faults.append(f"stray pixels {share:.1%}")
    bounds = box(alpha > 40)
    if bounds is None:
        faults.append("empty picture")
        return path.name, faults
    x0, y0, x1, y1 = bounds
    offset = max(abs((x0 + x1) / 2 / width - 0.5), abs((y0 + y1) / 2 / height - 0.5))
    if kind in CENTRE and offset > CENTRE[kind]:
        faults.append(f"off centre by {offset:.1%}")
    if kind in SPAN:
        low, high = SPAN[kind]
        spans = ((x1 - x0) / width, (y1 - y0) / height)
        span = spans[0] if kind == "namePlate" else max(spans)
        if not low <= span <= high:
            faults.append(f"fills {span:.0%} of the canvas, expected {low:.0%} to {high:.0%}")
    return path.name, faults


def inset_faults():
    plates = {p.stem for p in ART.glob("namePlate.*.webp")} | {p.stem for p in ART.glob("tradePlate.*.webp")}
    insets = json.loads(INSETS.read_text())
    faults = [(name, ["no name area in plate_insets.json"]) for name in sorted(plates - set(insets))]
    faults += [(name, ["name area for a plate that does not exist"]) for name in sorted(set(insets) - plates)]
    for name, edge in insets.items():
        if edge["top"] + edge["bottom"] > 0.85 or edge["leading"] + edge["trailing"] > 0.85 or min(edge.values()) < 0:
            faults.append((name, ["name area is too small"]))
    return faults


def collar_faults():
    names = {path.name for path in ART.glob("avatar.body.*.webp")}
    fronts = {name for name in names if not name.endswith(".back.webp")}
    return [(name, ["no collar behind the neck"]) for name in sorted(fronts) if name.replace(".webp", ".back.webp") not in names]


def main():
    files = sorted(str(p) for p in ART.iterdir() if p.suffix in (".webp", ".jpg", ".png"))
    files += sorted(str(p) for p in TROPHIES.iterdir() if p.suffix in (".webp", ".jpg", ".png"))
    with Pool(3) as pool:
        results = pool.map(check, files, chunksize=8)
    failed = [(name, faults) for name, faults in results if faults] + inset_faults() + collar_faults()
    for name, faults in failed:
        print(f"{name}: {'; '.join(faults)}")
    print(f"art fit: {len(files)} pictures, {len(failed)} with faults")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
