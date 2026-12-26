import glob, pathlib, sys
from PIL import Image, ImageDraw
H = pathlib.Path.home()
D = H / "ledger-films-compare/drawings/docs/mockups/owner-review"
S = H / "ledger-films-docs/docs/qa/shots79"
for page in sys.argv[1:]:
    drawings = sorted(D.glob(f"p{int(page):02d}-*.jpg"))
    shots = sorted(f for f in S.glob(f"p{int(page):02d}-*.jpg") if "-v2" not in f.name and "-small" not in f.name)
    top = [Image.open(f) for f in drawings]
    for im in top:
        im.thumbnail((1800, 1100))
    low = [Image.open(f) for f in shots]
    for im in low:
        im.thumbnail((330, 720))
    per = 6
    width = max([im.width for im in top] + [per * 336])
    height = sum(im.height + 30 for im in top) + ((len(low) + per - 1) // per) * 750
    sheet = Image.new("RGB", (width, height), (255, 0, 255))
    g = ImageDraw.Draw(sheet)
    y = 0
    for f, im in zip(drawings, top):
        g.text((6, y + 8), "DRAWING " + f.name, fill="black")
        sheet.paste(im, (0, y + 30))
        y += im.height + 30
    for i, (f, im) in enumerate(zip(shots, low)):
        x, yy = (i % per) * 336, y + (i // per) * 750
        g.text((x + 4, yy + 8), f.name, fill="black")
        sheet.paste(im, (x, yy + 28))
    sheet.save(H / f"ledger-films-compare/p{page}.jpg", quality=85)
    print(page, len(drawings), len(shots), sheet.size)
