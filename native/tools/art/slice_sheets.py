#!/usr/bin/env python3
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

GRID = 4
OUT_W, OUT_H = 400, 340
MARGIN = 1.22


def background(rgb):
    h, w, _ = rgb.shape
    edge = np.concatenate([rgb[:8].reshape(-1, 3), rgb[-8:].reshape(-1, 3), rgb[:, :8].reshape(-1, 3), rgb[:, -8:].reshape(-1, 3)])
    return np.median(edge, axis=0)


def foreground(rgb, bg, threshold):
    return np.abs(rgb - bg).max(axis=2) > threshold


def cuts(profile, length):
    out = [0]
    window = length // 9
    for i in range(1, GRID):
        centre = length * i // GRID
        lo, hi = centre - window, centre + window
        seg = profile[lo:hi]
        floor = seg.min()
        quiet = seg <= floor + 0.002
        best, best_len, start = centre, -1, None
        for k, q in enumerate(list(quiet) + [False]):
            if q and start is None:
                start = k
            elif not q and start is not None:
                run = k - start
                mid = lo + (start + k) // 2
                if run > best_len or (run == best_len and abs(mid - centre) < abs(best - centre)):
                    best, best_len = mid, run
                start = None
        out.append(best)
    out.append(length)
    return out


def crop_cell(img, rgb, mask, box, bg):
    x0, y0, x1, y1 = box
    sub = mask[y0:y1, x0:x1]
    ys, xs = np.nonzero(sub)
    cw, ch = x1 - x0, y1 - y0
    if len(xs) < 50:
        bx0, by0, bx1, by1 = 0, 0, cw, ch
    else:
        bx0, bx1 = np.percentile(xs, [0.5, 99.5])
        by0, by1 = np.percentile(ys, [0.5, 99.5])
    cx, cy = (bx0 + bx1) / 2, (by0 + by1) / 2
    aspect = OUT_W / OUT_H
    w = max((bx1 - bx0) * MARGIN, (by1 - by0) * MARGIN * aspect, cw * 0.6)
    h = w / aspect
    fill = tuple(int(v) for v in bg)
    canvas = Image.new("RGB", (int(round(w)), int(round(h))), fill)
    left, top = int(round(x0 + cx - w / 2)), int(round(y0 + cy - h / 2))
    src = img.crop((max(left, x0), max(top, y0), min(left + int(round(w)), x1), min(top + int(round(h)), y1)))
    canvas.paste(src, (max(left, x0) - left, max(top, y0) - top))
    return canvas.resize((OUT_W, OUT_H), Image.LANCZOS), len(xs) >= 50


def slice_sheet(path, keys, out_dir, threshold, quality):
    img = Image.open(path).convert("RGB")
    rgb = np.asarray(img).astype(np.int16)
    bg = background(rgb)
    mask = foreground(rgb, bg, threshold)
    xs = cuts(mask.mean(axis=0), img.width)
    ys = cuts(mask.mean(axis=1), img.height)
    report = []
    for r in range(GRID):
        for c in range(GRID):
            key = keys[r * GRID + c]
            if not key:
                continue
            cell, found = crop_cell(img, rgb, mask, (xs[c], ys[r], xs[c + 1], ys[r + 1]), bg)
            cell.save(out_dir / (key + ".jpg"), "JPEG", quality=quality, optimize=True, progressive=True)
            report.append((key, found))
    return xs, ys, report


def contact(out_dir, keys, dest):
    from PIL import ImageDraw
    tw, th = 200, 170
    sheet = Image.new("RGB", (tw * GRID, (th + 18) * GRID), (255, 255, 255))
    d = ImageDraw.Draw(sheet)
    for i, key in enumerate(keys):
        if not key:
            continue
        im = Image.open(out_dir / (key + ".jpg")).resize((tw, th))
        x, y = (i % GRID) * tw, (i // GRID) * (th + 18)
        sheet.paste(im, (x, y))
        d.text((x + 4, y + th + 3), key[:32], fill=(0, 0, 0))
    sheet.save(dest, "JPEG", quality=80)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("plan")
    p.add_argument("sheets")
    p.add_argument("out")
    p.add_argument("--contacts")
    p.add_argument("--only")
    p.add_argument("--threshold", type=int, default=22)
    p.add_argument("--quality", type=int, default=82)
    a = p.parse_args()
    plan = json.loads(Path(a.plan).read_text())
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    bad = 0
    for sheet in plan["sheets"]:
        name = sheet["name"]
        if a.only and name not in a.only.split(","):
            continue
        src = Path(a.sheets) / (name + ".png")
        if not src.exists():
            print(f"{name}: missing sheet", file=sys.stderr)
            continue
        keys = [cell["key"] if cell else None for cell in sheet["cells"]]
        xs, ys, report = slice_sheet(src, keys, out, a.threshold, a.quality)
        empty = [k for k, f in report if not f]
        bad += len(empty)
        print(f"{name}: cols {xs} rows {ys} cells {len(report)} empty {empty}")
        if a.contacts:
            Path(a.contacts).mkdir(parents=True, exist_ok=True)
            contact(out, keys, Path(a.contacts) / (name + ".jpg"))
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
