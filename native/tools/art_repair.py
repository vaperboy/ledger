#!/usr/bin/env python3
"""Art repairs: item caption crop, logo recolour, avatar seam feathering, dead asset removal, review sheets.

Usage: python3 -I native/tools/art_repair.py <items|logos|seams|deadsets|sheet> [--apply] [--skip NAME ...] [--out DIR]
Without --apply it only reports. Every command appends its lines to native/design/polish/art/repair-report.txt.
"""
import argparse, json, os, re, shutil, subprocess, sys
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
APP = os.path.join(ROOT, "native", "App", "Ledger")
CELLS = os.path.join(APP, "Resources", "art", "cells")
CONTENT = os.path.join(APP, "Resources", "Content", "art")
REPORT = os.path.join(ROOT, "native", "design", "polish", "art", "repair-report.txt")
BRASS_PALE = (246, 226, 178)
ITEM_CROP = (0, 0, 400, 341)

lines = []

def log(cmd, name, action, before="", after=""):
    lines.append(f"{cmd}\t{name}\t{action}\t{before}\t{after}")

def flush(apply):
    for l in lines:
        print(l)
    if apply and lines:
        os.makedirs(os.path.dirname(REPORT), exist_ok=True)
        with open(REPORT, "a") as f:
            f.write("\n".join(lines) + "\n")

def items(apply, skip):
    d = os.path.join(CELLS, "items")
    for n in sorted(os.listdir(d)):
        if not n.endswith(".jpg") or n in skip:
            continue
        p = os.path.join(d, n)
        im = Image.open(p)
        if im.size[1] == ITEM_CROP[3]:
            log("items", n, "skip-already-cropped", im.size, im.size)
            continue
        out = im.convert("RGB").crop(ITEM_CROP)
        log("items", n, "cropped", f"{im.size[0]}x{im.size[1]}", f"{out.size[0]}x{out.size[1]}")
        if apply:
            out.save(p, "JPEG", quality=90, subsampling=0)

def lum(a):
    return 0.2126 * a[..., 0] + 0.7152 * a[..., 1] + 0.0722 * a[..., 2]

def logos(apply, skip):
    d = os.path.join(CELLS, "logos")
    for n in sorted(os.listdir(d)):
        if not re.fullmatch(r"l\d+\.jpg", n) or n in skip:
            continue
        p = os.path.join(d, n)
        im = Image.open(p).convert("RGB")
        a = np.asarray(im).astype(np.float64)
        h, w = a.shape[:2]
        ring = np.concatenate([a[:8].reshape(-1, 3), a[-8:].reshape(-1, 3), a[8:-8, :8].reshape(-1, 3), a[8:-8, -8:].reshape(-1, 3)])
        bg = np.median(ring, axis=0)
        L = lum(a)
        lbg = lum(bg[None, :])[0]
        lmark = np.percentile(L, 5)
        t = np.clip((lbg - L) / max(lbg - lmark, 1), 0, 1)
        out = np.zeros((h, w, 4), dtype=np.uint8)
        out[..., 0], out[..., 1], out[..., 2] = BRASS_PALE
        out[..., 3] = np.round(255 * t).astype(np.uint8)
        q = os.path.join(d, n[:-4] + ".png")
        log("logos", n, "converted", os.path.getsize(p), "png")
        if apply:
            Image.fromarray(out, "RGBA").save(q, optimize=True)
            os.remove(p)
    m = os.path.join(d, "manifest.json")
    s = open(m).read()
    if '.jpg"' in s and apply:
        data = json.loads(s)
        txt = json.dumps(data, indent=1)
        txt = re.sub(r'"logos/(l\d+)\.jpg"', r'"logos/\1.png"', txt)
        open(m, "w").write(txt + ("\n" if s.endswith("\n") else ""))
    log("logos", "manifest.json", "jpg->png" if '.jpg"' in s else "unchanged")

def cuts(alpha):
    """Return (rows, cols) cut runs as (index, start, end, side) with side=-1/+1 direction of opaque side."""
    res = []
    h, w = alpha.shape
    for axis in (0, 1):
        A = alpha if axis == 0 else alpha.T
        H, W = A.shape
        for y in range(H - 1):
            for dy, (op, tr) in ((1, (A[y], A[y + 1])),):
                m = (op >= 200) & (tr == 0)
                # runs of at least 40
                x = 0
                while x < W:
                    if m[x]:
                        s = x
                        while x < W and m[x]:
                            x += 1
                        if x - s >= 40:
                            edge = y if dy == 1 else y + 1
                            res.append((axis, edge, s, x, -dy))
                    else:
                        x += 1
    return res

def seams(apply, skip):
    total = 0
    for n in sorted(os.listdir(CONTENT)):
        if not re.match(r"avatar\.(hair|body)\..*\.png$", n) or n in skip:
            continue
        p = os.path.join(CONTENT, n)
        im = Image.open(p).convert("RGBA")
        arr = np.asarray(im).copy()
        al = arr[..., 3].astype(np.float64)
        orig = al.copy()
        factor = np.ones_like(al)
        cs = cuts(orig)
        if not cs:
            continue
        for axis, edge, s, e, d in cs:
            for k in range(6):
                pos = edge + d * k
                if axis == 0:
                    if 0 <= pos < al.shape[0]:
                        factor[pos, s:e] = np.minimum(factor[pos, s:e], (k + 1) / 7)
                else:
                    if 0 <= pos < al.shape[1]:
                        factor[s:e, pos] = np.minimum(factor[s:e, pos], (k + 1) / 7)
        arr[..., 3] = np.round(orig * factor).astype(np.uint8)
        total += 1
        log("seams", n, f"feathered {len(cs)} cuts", os.path.getsize(p), "")
        if apply:
            Image.fromarray(arr, "RGBA").save(p, optimize=True)
    log("seams", "total", f"{total} files feathered")

def dead_targets():
    t = []
    assets = os.path.join(APP, "Assets.xcassets")
    t.append(os.path.join(assets, "Store"))
    t.append(os.path.join(assets, "Art"))
    t += [os.path.join(CELLS, "logos", n) for n in os.listdir(os.path.join(CELLS, "logos")) if re.fullmatch(r"l\d+\.jpg", n)]
    for n in os.listdir(CONTENT):
        if n.startswith(("avatar.av.", "event.", "city.")) and n.endswith(".png"):
            t.append(os.path.join(CONTENT, n))
        elif n.startswith("icon.") and n.endswith(".png") and n not in ("icon.gift.png", "icon.xpstar.png"):
            t.append(os.path.join(CONTENT, n))
    return t

def size_of(p):
    if os.path.isfile(p):
        return os.path.getsize(p)
    return sum(os.path.getsize(os.path.join(a, f)) for a, _, fs in os.walk(p) for f in fs)

def deadsets(apply, skip):
    hits = []
    for base in (os.path.join(ROOT, "native", "App"), os.path.join(ROOT, "native", "Engine")):
        for a, _, fs in os.walk(base):
            if ".build" in a or "Assets.xcassets" in a:
                continue
            for f in fs:
                if f.endswith((".swift", ".json")):
                    pth = os.path.join(a, f)
                    for i, l in enumerate(open(pth, errors="ignore"), 1):
                        # Engine ids (tips, messages) are not picture names, so only literal names count there.
                        dyn = r'|"(event|city|icon)\.\\\(' if base.endswith("App") else ""
                        if re.search(r'store\.band|avatar\.av\.|"(event|city)\.[A-Za-z]|"icon\.(?!gift|xpstar)[A-Za-z]' + dyn, l):
                            hits.append(f"{pth}:{i}: {l.strip()[:120]}")
    if hits:
        print("REFERENCES FOUND, nothing deleted:")
        print("\n".join(hits))
        log("deadsets", "references", f"{len(hits)} found")
        flush(apply)
        sys.exit(1)
    total = 0
    for t in dead_targets():
        sz = size_of(t)
        total += sz
        log("deadsets", os.path.relpath(t, ROOT), "deleted", sz, 0)
        if apply:
            shutil.rmtree(t) if os.path.isdir(t) else os.remove(t)
    log("deadsets", "total", "deleted bytes", total, 0)

def tile(paths, out, label):
    W, H, S = 6, 10, 160
    per = W * H
    for si in range(0, max(len(paths), 1), per):
        sheet = Image.new("RGB", (W * S, H * S), (11, 10, 9))
        for i, p in enumerate(paths[si:si + per]):
            try:
                im = Image.open(p).convert("RGBA")
            except Exception:
                continue
            im.thumbnail((S, S))
            bgt = Image.new("RGBA", im.size, (11, 10, 9, 255))
            bgt.alpha_composite(im)
            sheet.paste(bgt.convert("RGB"), ((i % W) * S, (i // W) * S))
        sheet.save(os.path.join(out, f"{label}-{si // per + 1:02d}.png"))

def sheet(apply, skip, out):
    os.makedirs(out, exist_ok=True)
    it = os.path.join(CELLS, "items")
    lg = os.path.join(CELLS, "logos")
    tile([os.path.join(it, n) for n in sorted(os.listdir(it)) if n.endswith(".jpg")], out, "items")
    tile([os.path.join(lg, n) for n in sorted(os.listdir(lg)) if re.fullmatch(r"l\d+\.(png|jpg)", n)], out, "logos")
    tile([os.path.join(CONTENT, n) for n in sorted(os.listdir(CONTENT)) if re.match(r"avatar\.(hair|body)\..*\.png$", n)], out, "seams")
    log("sheet", out, "written")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("command", choices=["items", "logos", "seams", "deadsets", "sheet"])
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--skip", nargs="*", default=[])
    ap.add_argument("--out", default=os.path.join(ROOT, "native", "tools", "out"))
    a = ap.parse_args()
    skip = set(a.skip)
    if a.command == "sheet":
        sheet(a.apply, skip, a.out)
    else:
        globals()[a.command](a.apply, skip)
    flush(a.apply)

main()
