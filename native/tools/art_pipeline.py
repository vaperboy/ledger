#!/usr/bin/env python3
import argparse
import io
import json
import math
import os
import subprocess
import sys
from collections import defaultdict

import numpy as np
from numpy.lib.stride_tricks import sliding_window_view
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
RES = os.path.join(ROOT, "App", "Ledger", "Resources")
ART = os.path.join(RES, "Content", "art")
CELLS = os.path.join(RES, "art", "cells")
XCASSETS = os.path.join(ROOT, "App", "Ledger", "Assets.xcassets")
SHEETS = [
    os.path.join(RES, "faces-sheet.jpg"),
    os.path.join(RES, "faces-suits.jpg"),
    os.path.join(RES, "art", "managers-sheet.jpg"),
    os.path.join(RES, "art", "workers-sheet.jpg"),
]
SHADOW_PREFIXES = {"trade", "artifact", "box", "icon", "world", "flair", "gold", "reward", "goldpack", "moneypack", "offer", "collection", "badge"}
RADIUS = 8
PSNR_MIN = 36.0
IMAGE_EXTS = (".png", ".jpg", ".webp")


def prefix_of(name):
    return name.split(".")[0]


def walk_files(path):
    if os.path.isfile(path):
        yield path
        return
    for base, _, names in os.walk(path):
        for n in sorted(names):
            yield os.path.join(base, n)


def audit(json_path):
    groups = {}
    for label, path in (("Content/art", ART), ("art/cells", CELLS), ("Assets.xcassets", XCASSETS)):
        prefixes = defaultdict(lambda: {"files": 0, "bytes": 0, "modes": defaultdict(int), "opaque": 0})
        total = 0
        count = 0
        for f in walk_files(path):
            size = os.path.getsize(f)
            total += size
            count += 1
            name = os.path.basename(f)
            if not name.lower().endswith(IMAGE_EXTS):
                continue
            entry = prefixes[prefix_of(name)]
            entry["files"] += 1
            entry["bytes"] += size
            if name.lower().endswith(".png"):
                with Image.open(f) as im:
                    entry["modes"][im.mode] += 1
                    rgba = im.convert("RGBA")
                    if int(np.asarray(rgba)[..., 3].min()) == 255:
                        entry["opaque"] += 1
        groups[label] = {
            "files": count,
            "mb": round(total / 1048576, 2),
            "prefixes": {
                k: {"files": v["files"], "mb": round(v["bytes"] / 1048576, 2), "png_modes": dict(v["modes"]), "opaque": v["opaque"]}
                for k, v in sorted(prefixes.items())
            },
        }
    sheets = [{"file": os.path.relpath(s, RES), "mb": round(os.path.getsize(s) / 1048576, 2)} for s in SHEETS if os.path.exists(s)]
    total_mb = sum(g["mb"] for g in groups.values()) + sum(s["mb"] for s in sheets)
    report = {"groups": groups, "face_sheets": sheets, "total_mb": round(total_mb, 2)}
    os.makedirs(os.path.dirname(os.path.abspath(json_path)), exist_ok=True)
    with open(json_path, "w") as fh:
        json.dump(report, fh, indent=2, sort_keys=True)
        fh.write("\n")
    print("total MB", report["total_mb"])


def sliding(arr, axis, radius, fn):
    pad = [(0, 0)] * arr.ndim
    pad[axis] = (radius, radius)
    padded = np.pad(arr, pad, mode="edge")
    windows = sliding_window_view(padded, 2 * radius + 1, axis=axis)
    return fn(windows, axis=-1)


def sep_max(arr, radius):
    return sliding(sliding(arr, 0, radius, np.max), 1, radius, np.max)


def sep_min(arr, radius):
    return sliding(sliding(arr, 0, radius, np.min), 1, radius, np.min)


def sep_mean(arr, radius):
    return sliding(sliding(arr, 0, radius, np.mean), 1, radius, np.mean)


def deband(rgb):
    c = rgb.astype(np.float32)
    rng = np.zeros(c.shape[:2], dtype=np.float32)
    blur = np.empty_like(c)
    for ch in range(3):
        plane = c[..., ch]
        spread = sep_max(plane, RADIUS) - sep_min(plane, RADIUS)
        rng = np.maximum(rng, spread)
        blur[..., ch] = sep_mean(plane, RADIUS)
    w = np.clip((14.0 - rng) / 6.0, 0.0, 1.0)[..., None]
    out = c * (1.0 - w) + blur * w
    gen = np.random.default_rng(0)
    noise = (gen.random(out.shape[:2]) + gen.random(out.shape[:2]) - 1.0) * 0.5
    out = out + noise[..., None].astype(np.float32)
    return np.clip(np.rint(out), 0, 255).astype(np.uint8)


def psnr(a, b):
    mse = float(np.mean((a.astype(np.float64) - b.astype(np.float64)) ** 2))
    if mse == 0:
        return 99.0
    return 10.0 * math.log10(255.0 * 255.0 / mse)


def remove_shadow(arr):
    alpha = arr[..., 3]
    h, w = alpha.shape
    core = alpha >= 235
    near = sep_max(core.astype(np.uint8), 2).astype(bool)
    rgb = arr[..., :3].astype(np.int16)
    sat = rgb.max(axis=2) - rgb.min(axis=2)
    lum = rgb.mean(axis=2)
    cand = (alpha > 0) & (alpha < 235) & ~near & (sat < 20) & (lum >= 40) & (lum <= 210)
    below_right = np.zeros_like(core)
    for k in range(3, 29):
        if k >= h or k >= w:
            break
        below_right[k:, k:] |= core[: h - k, : w - k]
    shadow = cand & below_right
    count = int(shadow.sum())
    if count >= 0.015 * w * h:
        arr = arr.copy()
        arr[..., 3][shadow] = 0
        return arr, count
    return arr, 0


def encode(arr, stem, directory):
    h, w = arr.shape[:2]
    if int(arr[..., 3].min()) == 255:
        path = os.path.join(directory, stem + ".jpg")
        Image.fromarray(arr[..., :3], "RGB").save(path, "JPEG", quality=88, subsampling=0, optimize=True, progressive=False)
    else:
        path = os.path.join(directory, stem + ".webp")
        Image.fromarray(arr, "RGBA").save(path, "WEBP", quality=90, alpha_quality=100, method=6)
    return path


def process(path, no_shadow):
    name = os.path.basename(path)
    src = Image.open(path)
    src.load()
    mode = src.mode
    rgba = np.array(src.convert("RGBA"))
    debanded = False
    value = 0.0
    if mode == "P":
        candidate = rgba.copy()
        candidate[..., :3] = deband(rgba[..., :3])
        value = psnr(rgba[..., :3], candidate[..., :3])
        if value >= PSNR_MIN:
            rgba = candidate
            debanded = True
    removed = 0
    if prefix_of(name) in SHADOW_PREFIXES and int(rgba[..., 3].min()) != 255 and name not in no_shadow:
        rgba, removed = remove_shadow(rgba)
    return src.size, rgba, debanded, removed, value


def reencode(apply, no_shadow):
    pngs = sorted(n for n in os.listdir(ART) if n.lower().endswith(".png"))
    stems = defaultdict(list)
    for n in os.listdir(ART):
        if n.lower().endswith(IMAGE_EXTS):
            stems[os.path.splitext(n)[0]].append(n)
    clash = sorted(k for k, v in stems.items() if len(v) > 1)
    if clash:
        print("stems with more than one image file:")
        for k in clash:
            print(" ", k, stems[k])
        return 1
    for n in pngs:
        path = os.path.join(ART, n)
        size, rgba, debanded, removed, value = process(path, no_shadow)
        old_kb = os.path.getsize(path) / 1024
        stem = os.path.splitext(n)[0]
        if apply:
            out = encode(rgba, stem, ART)
            with Image.open(out) as check:
                ok = check.size == size
            if not ok:
                print("size mismatch, kept png:", n)
                os.remove(out)
                continue
            new_kb = os.path.getsize(out) / 1024
            os.remove(path)
        else:
            buf = io.BytesIO()
            if int(rgba[..., 3].min()) == 255:
                Image.fromarray(rgba[..., :3], "RGB").save(buf, "JPEG", quality=88, subsampling=0, optimize=True, progressive=False)
            else:
                Image.fromarray(rgba, "RGBA").save(buf, "WEBP", quality=90, alpha_quality=100, method=6)
            new_kb = len(buf.getvalue()) / 1024
        print("%s old=%.0fKB new=%.0fKB debanded=%s shadow=%d psnr=%.1f" % (n, old_kb, new_kb, "yes" if debanded else "no", removed, value))
    return 0


def add(category, ident, image):
    arr = np.array(Image.open(image).convert("RGBA"))
    stem = "%s.%s" % (category, ident)
    path = encode(arr, stem, ART)
    print("wrote", path)
    return 0


def fit(im, box):
    scale = min(box / im.width, box / im.height)
    size = (max(1, int(im.width * scale)), max(1, int(im.height * scale)))
    return im.resize(size, Image.LANCZOS)


def main(argv):
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="cmd", required=True)
    a = sub.add_parser("audit")
    a.add_argument("--json", required=True)
    r = sub.add_parser("reencode")
    g = r.add_mutually_exclusive_group(required=True)
    g.add_argument("--dry-run", action="store_true")
    g.add_argument("--apply", action="store_true")
    r.add_argument("--no-shadow", nargs="*", default=[])
    s = sub.add_parser("sheet")
    s.add_argument("--out", required=True)
    d = sub.add_parser("add")
    d.add_argument("category")
    d.add_argument("id")
    d.add_argument("image")
    args = p.parse_args(argv)
    if args.cmd == "audit":
        audit(args.json)
        return 0
    if args.cmd == "reencode":
        return reencode(args.apply, set(args.no_shadow))
    if args.cmd == "sheet":
        return sheet_main(args.out)
    return add(args.category, args.id, args.image)


def sheet_main(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    repo = os.path.abspath(os.path.join(ROOT, ".."))
    rel = os.path.relpath(ART, repo)
    names = subprocess.run(["git", "ls-tree", "--name-only", "HEAD", rel + "/"], capture_output=True, text=True, cwd=repo).stdout.split()
    tile = 160
    half = tile // 2
    cols, rows = 6, 10
    background = (0x0B, 0x0A, 0x09, 255)
    items = []
    for full in names:
        base = os.path.basename(full)
        if not base.lower().endswith(".png"):
            continue
        stem = os.path.splitext(base)[0]
        after = None
        for ext in (".webp", ".jpg", ".png"):
            cand = os.path.join(ART, stem + ext)
            if os.path.exists(cand):
                after = cand
                break
        if after is None:
            continue
        raw = subprocess.run(["git", "show", "HEAD:" + full], capture_output=True, cwd=repo).stdout
        before = Image.open(io.BytesIO(raw)).convert("RGBA")
        later = Image.open(after).convert("RGBA")
        if before.mode == "RGBA" and np.array_equal(np.asarray(before), np.asarray(later)):
            continue
        diff = np.abs(np.asarray(before).astype(np.int16) - np.asarray(later).astype(np.int16)).max()
        if diff == 0:
            continue
        items.append((before, later))
    per = cols * rows
    count = 0
    for i in range(0, len(items), per):
        canvas = Image.new("RGBA", (cols * tile, rows * tile), background)
        for j, (before, later) in enumerate(items[i:i + per]):
            x = (j % cols) * tile
            y = (j // cols) * tile
            for k, im in enumerate((before, later)):
                f = fit(im, half)
                canvas.alpha_composite(f, (x + k * half + (half - f.width) // 2, y + (tile - f.height) // 2))
        canvas.convert("RGB").save(os.path.join(out_dir, "sheet-%02d.png" % (i // per + 1)))
        count += 1
    print("sheets", count, "tiles", len(items))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
