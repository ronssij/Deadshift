# Fixes the straight-down (S) and straight-up (N) rows of Rook's crawl sheet. Seen from the game's
# camera, a body lying flat toward or away from it is almost all foreshortened and reads as a short
# standing figure. So S borrows the SE row and N the NW row: Rook still lies along the ground, a
# little turned, with the same body as every other direction.
# Run after re-exporting sprites: python3 tools/make_prone_ns.py
import json, os
from PIL import Image

HERE = os.path.dirname(__file__)
CH = os.path.join(HERE, "..", "assets", "chars")
meta = json.load(open(os.path.join(CH, "meta.json")))
CW, CHH = meta["cell"]
ROWS = "S SW W NW N NE E SE".split()

for name in ["hero_crawl"]:
    path = os.path.join(CH, name + ".png")
    im = Image.open(path).convert("RGBA")
    for row, src in (("S", "SE"), ("N", "NW")):
        r, s = ROWS.index(row), ROWS.index(src)
        strip = im.crop((0, s * CHH, im.width, s * CHH + CHH))
        im.paste(strip, (0, r * CHH))
    im.save(path)
    print("copied SE into S and NW into N of", name)
