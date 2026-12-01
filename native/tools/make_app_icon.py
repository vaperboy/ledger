# Renders the app icon: the gold Ledger mark on the stage ground, at every size iPhone needs.
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

BG = (9, 8, 7)
GLOW = (0xF2, 0xC9, 0xA0)
BLOOM = (0xF0, 0xD4, 0x9A)
STOPS = [
    (0.00, (0xFB, 0xEB, 0xC2)),
    (0.34, (0xE6, 0xC9, 0x93)),
    (0.68, (0xD0, 0xAC, 0x74)),
    (1.00, (0xB8, 0x93, 0x5C)),
]
MASTER = 1024
RENDER = 4096
LANCZOS = Image.Resampling.LANCZOS


def color_at(t):
    t = min(1.0, max(0.0, t))
    for (t0, c0), (t1, c1) in zip(STOPS, STOPS[1:]):
        if t <= t1:
            f = (t - t0) / (t1 - t0)
            return tuple(round(a + (b - a) * f) for a, b in zip(c0, c1))
    return STOPS[-1][1]


def vertical_gradient(size, top, bottom):
    g = Image.new("RGB", (size, size))
    d = ImageDraw.Draw(g)
    for y in range(size):
        d.line([(0, y), (size, y)], fill=color_at((y - top) / (bottom - top)))
    return g


def glow_mask(size):
    w = size * 0.77
    h = size * 0.49
    cx = size * 0.5
    cy = size * -0.03
    radial = Image.radial_gradient("L").resize((round(w), round(h)), Image.Resampling.BILINEAR)
    lut = [round(255 * 0.18 * max(0.0, 1 - v / (0.7 * 255))) for v in range(256)]
    mask = Image.new("L", (size, size), 0)
    mask.paste(radial.point(lut), (round(cx - w / 2), round(cy - h / 2)))
    return mask


def mark_points(ox, oy, s):
    def P(x, y):
        return (ox + x * s, oy + y * s)

    pts = []
    n = 200
    for i in range(n + 1):
        pts.append(P(7, 3.5 + (17.5 - 3.5) * i / n))
    p0, c, p2 = (7, 17.5), (7, 19.5), (9, 19.5)
    m = 200
    for i in range(1, m + 1):
        t = i / m
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * c[0] + t ** 2 * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * c[1] + t ** 2 * p2[1]
        pts.append(P(x, y))
    for i in range(1, n + 1):
        pts.append(P(9 + (21 - 9) * i / n, 19.5))
    return pts


def stroke_mask(size, pts, width):
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    d.line(pts, fill=255, width=round(width), joint="curve")
    r = width / 2
    for x, y in (pts[0], pts[-1]):
        d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    return mask


def render_master(size=RENDER):
    img = Image.new("RGB", (size, size), BG)
    img = Image.composite(Image.new("RGB", (size, size), GLOW), img, glow_mask(size))

    box = 0.62 * size
    s = box / 24
    ox = (size - box) / 2
    oy = (size - box) / 2
    pts = mark_points(ox, oy, s)
    mark = stroke_mask(size, pts, 0.06 * size)

    bloom = mark.filter(ImageFilter.GaussianBlur(0.03 * size)).point(lambda v: round(v * 0.45))
    img = Image.composite(Image.new("RGB", (size, size), BLOOM), img, bloom)

    fill = vertical_gradient(size, oy, oy + box)
    img = Image.composite(fill, img, mark)
    return img


def main():
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    master = render_master().resize((MASTER, MASTER), LANCZOS).convert("RGB")

    master.save(os.path.join(out_dir, "AppIcon.png"), "PNG", optimize=True)
    master.save(os.path.join(out_dir, "icon-marketing-1024.png"), "PNG", optimize=True)

    sizes = {
        "icon-iphone-20@2x.png": 40,
        "icon-iphone-20@3x.png": 60,
        "icon-iphone-29@2x.png": 58,
        "icon-iphone-29@3x.png": 87,
        "icon-iphone-40@2x.png": 80,
        "icon-iphone-40@3x.png": 120,
        "icon-iphone-60@2x.png": 120,
        "icon-iphone-60@3x.png": 180,
    }
    for name, px in sizes.items():
        master.resize((px, px), LANCZOS).save(os.path.join(out_dir, name), "PNG", optimize=True)


if __name__ == "__main__":
    main()
