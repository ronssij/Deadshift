# Redraws the straight-up (N) and straight-down (S) rows of Rook's crawl sheet. The look-dev renderer draws those two head-on, so they read as a
# short standing figure. Here each frame of the east-facing row is turned upright (head up for N,
# head down for S) and squashed to the iso ground's 2:1, so the body lies along the screen's
# vertical. Run after re-exporting sprites: python3 tools/make_prone_ns.py
import json, os
from PIL import Image

HERE = os.path.dirname(__file__)
CH = os.path.join(HERE, "..", "assets", "chars")
meta = json.load(open(os.path.join(CH, "meta.json")))
CW, CHH = meta["cell"]
AX, AY = meta["anchor"]
ROWS = "S SW W NW N NE E SE".split()
S_, N_, E_ = ROWS.index("S"), ROWS.index("N"), ROWS.index("E")

sheets = ["hero_crawl"]
for name in sheets:
    path = os.path.join(CH, name + ".png")
    im = Image.open(path).convert("RGBA")
    n = im.width // CW
    for f in range(n):
        cell = im.crop((f * CW, E_ * CHH, f * CW + CW, E_ * CHH + CHH))
        box = cell.getbbox()
        if not box:
            continue
        body = cell.crop(box)
        # the anchor's place inside the body, so the turned body stays where Rook stands
        for row, turn in ((N_, Image.ROTATE_90), (S_, Image.ROTATE_270)):
            b = body.transpose(turn)  # E faces right: turning it 90 CCW puts the head up
            b = b.resize((b.width, max(1, round(b.height * 0.6))), Image.NEAREST)
            out = Image.new("RGBA", (CW, CHH))
            out.alpha_composite(b, (AX - b.width // 2, AY + 1 - b.height + b.height // 3))
            im.paste((0, 0, 0, 0), (f * CW, row * CHH, f * CW + CW, row * CHH + CHH))
            im.alpha_composite(out, (f * CW, row * CHH))
    im.save(path)
    print("redrew N and S rows of", name, "(%d frames)" % n)
