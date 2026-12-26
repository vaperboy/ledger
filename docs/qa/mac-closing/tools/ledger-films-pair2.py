import pathlib, sys
from PIL import Image, ImageDraw
H = pathlib.Path.home()
M = H / "ledger-films-compare/drawings/docs/mockups"
S = H / "ledger-films-docs/docs/qa/shots79"
out, spec = sys.argv[1], sys.argv[2:]
drawings = [Image.open(M / d) for d in spec[0].split(",")]
for im in drawings:
    im.thumbnail((2000, 1100))
shots = []
for pattern in spec[1].split(","):
    shots += sorted(S.glob(pattern))
low = [Image.open(f) for f in shots]
for im in low:
    im.thumbnail((330, 720))
per = 6
width = max([im.width for im in drawings] + [per * 336])
height = sum(im.height + 10 for im in drawings) + ((len(low) + per - 1) // per) * 750
sheet = Image.new("RGB", (width, height), (255, 0, 255))
g = ImageDraw.Draw(sheet)
y = 0
for im in drawings:
    sheet.paste(im, (0, y))
    y += im.height + 10
for i, (f, im) in enumerate(zip(shots, low)):
    x, yy = (i % per) * 336, y + (i // per) * 750
    g.text((x + 4, yy + 8), f.name, fill="black")
    sheet.paste(im, (x, yy + 28))
sheet.save(H / f"ledger-films-compare/{out}.jpg", quality=85)
