# Draws the DEADSHIFT logo as pixel art from the game's own pixel font (no third-party art).
# Rusted stencil letters, chipped edges, a crack that shifts the lower half sideways, a few drips.
# Run: python3 tools/make_logo.py  -> writes assets/ui/logo.png and boot.png (the startup screen), then re-import in Godot.
# Other titles in the same style: python3 tools/make_logo.py PAUSED paused.png
import os, random, sys
from PIL import Image

HERE = os.path.dirname(__file__)
UI = os.path.join(HERE, "..", "assets", "ui")
S = 4  # each font pixel becomes S x S logo pixels
TEXT, FILE = sys.argv[1:3] if len(sys.argv) > 2 else ("DEADSHIFT", "logo.png")
rnd = random.Random(5)

# read the bitmap font (BMFont text format)
glyphs = {}
for line in open(os.path.join(UI, "pixel.fnt")):
    if line.startswith("char "):
        kv = dict(p.split("=") for p in line.split()[1:])
        glyphs[int(kv["id"])] = {k: int(v) for k, v in kv.items()}
sheet = Image.open(os.path.join(UI, "pixel.png")).convert("RGBA")

# letters at font scale, then blown up
adv = sum(glyphs[ord(ch)]["xadvance"] for ch in TEXT) - 1
mask = Image.new("L", (adv, 9), 0)
x = 0
for ch in TEXT:
    g = glyphs[ord(ch)]
    gl = sheet.crop((g["x"], g["y"], g["x"] + g["width"], g["y"] + g["height"])).split()[3]
    mask.paste(gl, (x + g["xoffset"], g["yoffset"]))
    x += g["xadvance"]
big = mask.resize((adv * S, 9 * S), Image.NEAREST)

PAD = 6
W, H = big.width + PAD * 2 + 6, big.height + PAD * 2 + 10
fill = [[False] * W for _ in range(H)]
for yy in range(big.height):
    for xx in range(big.width):
        if big.getpixel((xx, yy)) > 128:
            fill[yy + PAD][xx + PAD] = True

# the crack: a thin slanted break through the letters (moving them made the word hard to read) (the "shift")
def below_crack(xx, yy):
    return yy > PAD + 4.2 * S + (xx - W / 2) * 0.03
shifted = [[False] * W for _ in range(H)]
for yy in range(H):
    for xx in range(W):
        if fill[yy][xx]:
            if below_crack(xx, yy):
                shifted[yy][xx] = True
            else:
                shifted[yy][xx] = True
fill = shifted
# clear a 1 px gap along the crack
for xx in range(W):
    yc = int(PAD + 4.2 * S + (xx - W / 2) * 0.03) + 1
    if 0 <= yc < H:
        fill[yc][xx] = False

# chips: bite small holes out of the edges
for _ in range(35):
    xx, yy = rnd.randrange(W), rnd.randrange(H)
    if fill[yy][xx] and not all(fill[yy + dy][xx + dx] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if 0 <= xx + dx < W and 0 <= yy + dy < H):
        fill[yy][xx] = False

# drips running down from the bottom of some letters
bottom = max(yy for yy in range(H) for xx in range(W) if fill[yy][xx])
for xx in range(PAD, W - PAD):
    if fill[bottom][xx] and rnd.random() < 0.12:
        for d in range(rnd.randint(2, 7)):
            if bottom + 1 + d < H:
                fill[bottom + 1 + d][xx] = True

# paint: rust gradient, grime specks, dark outline and a drop shadow
TOP, MID, LOW = (236, 180, 76), (196, 112, 40), (120, 52, 24)
img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
def col_at(yy):
    k = (yy - PAD) / big.height
    a, b, kk = (TOP, MID, k * 2) if k < 0.5 else (MID, LOW, (k - 0.5) * 2)
    kk = max(0.0, min(1.0, kk))
    return tuple(int(a[i] + (b[i] - a[i]) * kk) for i in range(3))
for yy in range(H):
    for xx in range(W):
        if fill[yy][xx]:
            c = col_at(min(yy, PAD + big.height))
            r = rnd.random()
            if r < 0.05:
                c = tuple(int(v * 0.6) for v in c)  # grime
            elif r < 0.08:
                c = tuple(min(255, int(v * 1.15)) for v in c)  # worn shine
            img.putpixel((xx, yy), c + (255,))
out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
for yy in range(H):  # shadow 2 px down-right, then a 1 px dark outline
    for xx in range(W):
        if fill[yy][xx]:
            for dx, dy in ((2, 2), (1, 2), (2, 1)):
                if xx + dx < W and yy + dy < H:
                    out.putpixel((xx + dx, yy + dy), (10, 6, 4, 170))
for yy in range(H):
    for xx in range(W):
        if fill[yy][xx]:
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    if 0 <= xx + dx < W and 0 <= yy + dy < H and not fill[yy + dy][xx + dx]:
                        out.putpixel((xx + dx, yy + dy), (28, 14, 8, 255))
out.alpha_composite(img)
out = out.crop(out.getbbox())
out.save(os.path.join(UI, FILE))
print("wrote", FILE, out.size)
if FILE == "logo.png":  # startup screen, in place of Godot's own: the logo at double size where the intro shows it
    boot = Image.new("RGB", (640, 360))
    logo2 = out.resize((out.width * 2, out.height * 2), Image.NEAREST)
    boot.paste(logo2, ((640 - logo2.width) // 2, (360 - logo2.height) // 2 - 8), logo2)
    boot.save(os.path.join(UI, "boot.png"))
