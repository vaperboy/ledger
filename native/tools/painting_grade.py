import sys
import numpy as np
from PIL import Image

W, H = 1440, 2560
BLACK = np.array([9, 8, 7], dtype=np.float64) / 255.0
CAP = np.array([255, 241, 204], dtype=np.float64) / 255.0
FADE_START, FADE_END = 1540, 1900


def fit(img):
    scale = max(W / img.width, H / img.height)
    size = (max(W, round(img.width * scale)), max(H, round(img.height * scale)))
    img = img.resize(size, Image.LANCZOS)
    left = (img.width - W) // 2
    top = (img.height - H) // 2
    return img.crop((left, top, left + W, top + H))


def grade(arr):
    low = np.percentile(arr, 0.5, axis=(0, 1))
    arr = np.clip(arr - low, 0, 1)
    arr = BLACK + arr * (1 - BLACK)
    arr = np.minimum(arr, CAP)
    r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
    mx = arr.max(axis=2)
    mn = arr.min(axis=2)
    delta = mx - mn
    sat = np.where(mx > 0, delta / np.maximum(mx, 1e-9), 0)
    safe = np.maximum(delta, 1e-9)
    hue = np.where(
        mx == r, ((g - b) / safe) % 6,
        np.where(mx == g, (b - r) / safe + 2, (r - g) / safe + 4),
    ) * 60.0
    gold = (hue >= 30) & (hue <= 55) & (sat >= 0.25)
    grey = arr.mean(axis=2, keepdims=True)
    muted = grey + (arr - grey) * 0.7
    return np.where(gold[..., None], arr, muted)


def fade(arr):
    y = np.arange(H, dtype=np.float64)
    t = np.clip((y - FADE_START) / (FADE_END - FADE_START), 0, 1)
    s = (t * t * (3 - 2 * t))[:, None, None]
    return arr * (1 - s) + BLACK * s


def main():
    src, ident = sys.argv[1], sys.argv[2]
    suffix = ident.split(".", 1)[1] if ident.startswith("moment.") else ident
    img = fit(Image.open(src).convert("RGB"))
    arr = np.asarray(img, dtype=np.float64) / 255.0
    arr = fade(grade(arr))
    out = Image.fromarray(np.clip(arr * 255 + 0.5, 0, 255).astype(np.uint8))
    dest = f"native/App/Ledger/Resources/Content/art/moment.{suffix}.jpg"
    out.save(dest, "JPEG", quality=88, subsampling=0)


main()
