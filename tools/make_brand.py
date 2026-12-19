# Logo files for stores, socials and the app icon, made from the in-game logo (assets/ui/logo.png).
# Run: python3 tools/make_logo.py first if the logo changed, then python3 tools/make_brand.py
# Writes branding/: logo.png (transparent), logo_card.png (1920x1080 on dark), icon.png (1024x1024).
import os, random, math
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(__file__)
ROOT = os.path.join(HERE, "..")
UI = os.path.join(ROOT, "assets", "ui")
OUT = os.path.join(ROOT, "branding")
os.makedirs(OUT, exist_ok=True)
open(os.path.join(OUT, ".gdignore"), "w").close()  # not a game resource
rnd = random.Random(7)
logo = Image.open(os.path.join(UI, "logo.png")).convert("RGBA")


def scale(im, k):
    return im.resize((im.width * k, im.height * k), Image.NEAREST)


def pixel_text(text, k, color):
    # the game's own pixel font, blown up k times
    glyphs = {}
    for line in open(os.path.join(UI, "pixel.fnt")):
        if line.startswith("char "):
            kv = dict(p.split("=") for p in line.split()[1:])
            glyphs[int(kv["id"])] = {a: int(b) for a, b in kv.items()}
    sheet = Image.open(os.path.join(UI, "pixel.png")).convert("RGBA")
    w = sum(glyphs[ord(c)]["xadvance"] for c in text)
    m = Image.new("L", (w, 10), 0)
    x = 0
    for c in text:
        g = glyphs[ord(c)]
        m.paste(sheet.crop((g["x"], g["y"], g["x"] + g["width"], g["y"] + g["height"])).split()[3], (x + g["xoffset"], g["yoffset"]))
        x += g["xadvance"]
    im = Image.new("RGBA", m.size, color)
    im.putalpha(m)
    return scale(im.crop(im.getbbox()), k)


def backdrop(w, h, glow_at, glow_r):
    # near-black with a warm glow, faint embers and film grain
    bg = Image.new("RGB", (w, h), (8, 6, 7))
    glow = Image.new("L", (w, h), 0)
    ImageDraw.Draw(glow).ellipse((glow_at[0] - glow_r, glow_at[1] - glow_r * 0.42, glow_at[0] + glow_r, glow_at[1] + glow_r * 0.42), fill=110)
    glow = glow.filter(ImageFilter.GaussianBlur(glow_r * 0.35))
    bg = Image.composite(Image.new("RGB", (w, h), (120, 46, 16)), bg, glow)
    px = bg.load()
    for _ in range(w * h // 60):
        x, y = rnd.randrange(w), rnd.randrange(h)
        v = rnd.randint(-6, 6)
        r, g, b = px[x, y]
        px[x, y] = (max(0, r + v), max(0, g + v), max(0, b + v))
    d = ImageDraw.Draw(bg)
    unit = max(2, w // 320)
    for _ in range(70):  # embers rising out of the glow
        a = rnd.random() * math.tau
        rr = rnd.random() ** 0.6 * glow_r
        x = glow_at[0] + math.cos(a) * rr
        y = glow_at[1] - abs(math.sin(a)) * rr * 0.9
        c = (255, rnd.randint(110, 170), 60)
        d.rectangle((x, y, x + unit - 1, y + unit - 1), fill=c)
    # vignette
    vig = Image.new("L", (w, h), 0)
    ImageDraw.Draw(vig).ellipse((-w * 0.15, -h * 0.25, w * 1.15, h * 1.25), fill=255)
    vig = vig.filter(ImageFilter.GaussianBlur(w * 0.08))
    return Image.composite(bg, Image.new("RGB", (w, h), (0, 0, 0)), vig).convert("RGBA")


# 1. transparent logo, 6x
big = scale(logo, 6)
big.save(os.path.join(OUT, "logo.png"))

# 2. 1920x1080 card: glow, logo, red rule, tagline
W, H = 1920, 1080
k = 8
lg = scale(logo, k)
card = backdrop(W, H, (W // 2, H // 2 - 40), 760)
lx, ly = (W - lg.width) // 2, H // 2 - lg.height // 2 - 70
card.alpha_composite(lg, (lx, ly))
rw = int(lg.width * 0.7)
ImageDraw.Draw(card).rectangle(((W - rw) // 2, ly + lg.height + 28, (W + rw) // 2, ly + lg.height + 28 + k - 3), fill=(190, 50, 30))
tag = pixel_text("SCAVENGE BY DAY.  HOLD THE BASE BY NIGHT.", 4, (214, 200, 180, 255))
card.alpha_composite(tag, ((W - tag.width) // 2, ly + lg.height + 80))
card.convert("RGB").save(os.path.join(OUT, "logo_card.png"))

# 3. 1024 icon: a 128x128 pixel-art scene, blown up 8x. A blood-red sun sets behind the
# ruined town; the dead walk out of it toward you, eyes lit. The walkers are the game's own sprites.
G = 128
rs = random.Random(11)
px = Image.new("RGBA", (G, G))
d = ImageDraw.Draw(px)
for y in range(G):  # sky: near-black at the top to burnt orange at the horizon
    k = y / (G - 1)
    top, low = (22, 8, 10), (178, 62, 22)
    d.line((0, y, G, y), fill=tuple(int(top[i] + (low[i] - top[i]) * k ** 1.6) for i in range(3)))
cx, cy, r = 64, 66, 34  # the sun, banded like old pixel-art sunsets
for y in range(cy - r, cy + r + 1):
    for x in range(cx - r, cx + r + 1):
        if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
            band = (y - (cy - r)) / (2 * r)
            gap = y > cy and (y - cy) % 6 < 2  # horizontal cuts in the lower half
            if not gap:
                px.putpixel((x, y), (255, int(200 - 130 * band), int(80 - 60 * band), 255))
for _ in range(40):  # stars and ash in the dark sky
    x, y = rs.randrange(G), rs.randrange(36)
    px.putpixel((x, y), (120, 70, 60, 255))
# ruined skyline: broken buildings, a leaning pole, gaps
sky = (14, 6, 8, 255)
x = 0
while x < G:
    w = rs.randint(7, 18)
    h = rs.randint(10, 32)
    top = 92 - h
    for xx in range(x, min(G, x + w)):
        broken = rs.random() < 0.35
        t = top + (rs.randint(0, 6) if broken else 0)
        d.line((xx, t, xx, G), fill=sky)
    for _ in range(rs.randint(1, 5)):  # a lit window here and there
        wx, wy = rs.randrange(x, min(G - 1, x + w)), rs.randrange(top + 3, 92)
        px.putpixel((wx, wy), (120, 50, 20, 255))
    x += w + rs.choice((0, 0, 2, 4))
d.line((104, 56, 111, 92), fill=sky)  # leaning streetlight
d.line((100, 56, 105, 56), fill=sky)
d.rectangle((0, 92, G, G), fill=(10, 4, 6, 255))  # the street
for y in range(94, G, 4):  # faint cracks in the asphalt
    d.point((rs.randrange(G), y), fill=(30, 12, 10, 255))
# the logo's D in front of the sun, the dead walking in front of it
cols = [any(logo.getpixel((x, y))[3] > 200 for y in range(logo.height)) for x in range(logo.width)]
end = cols.index(True)
while end < logo.width and cols[end]:
    end += 1
d_letter = logo.crop((0, 0, end + 2, logo.height))  # the D with its outline, shadow and drips; not the E
d_letter = d_letter.crop(d_letter.getbbox())
d_letter = scale(d_letter, 2)
px.alpha_composite(d_letter, (64 - d_letter.width // 2, 4))  # top centre, its drips running into the sun
# the walkers: in-game sprite, facing the camera, as silhouettes with a rim of sunlight and lit eyes
walk = Image.open(os.path.join(ROOT, "assets", "chars", "walker_walk.png")).convert("RGBA")
def walker(frame, k, at, flip=False):
    c = walk.crop((frame * 80, 0, frame * 80 + 80, 64))
    c = c.crop(c.getbbox())
    if flip:
        c = c.transpose(Image.FLIP_LEFT_RIGHT)
    a = c.split()[3]
    # backlit: the sprite's own colours, darkened and tinted red, so arms, shirt and legs still read
    sil = Image.new("RGBA", c.size, (0, 0, 0, 0))
    w, h = c.size
    for yy in range(h):
        for xx in range(w):
            r_, g_, b_, al = c.getpixel((xx, yy))
            if al > 128:
                sil.putpixel((xx, yy), (int(r_ * 0.42 + 18), int(g_ * 0.30 + 4), int(b_ * 0.28 + 4), 255))
    for yy in range(h):  # rim of sunlight on top edges only
        for xx in range(w):
            if a.getpixel((xx, yy)) > 128 and (yy == 0 or a.getpixel((xx, yy - 1)) < 128):
                sil.putpixel((xx, yy), (230, 110, 40, 255))
    # two eye pixels, a third of the way into the head
    ex = w // 2 - 1
    ey = max(2, h // 9)
    sil.putpixel((ex, ey), (255, 60, 40, 255))
    sil.putpixel((ex + 2 if ex + 2 < w else ex + 1, ey), (255, 60, 40, 255))
    sil = scale(sil, k)
    px.alpha_composite(sil, (at[0] - sil.width // 2, at[1] - sil.height))
walker(1, 1, (30, 100), True)
walker(3, 1, (96, 101))
walker(2, 1, (44, 106))
walker(1, 1, (84, 108))
walker(0, 2, (66, 122))  # the closest one, twice the size
S = 1024
icon = scale(px, S // G)
vig = Image.new("L", (S, S), 0)
ImageDraw.Draw(vig).ellipse((-S * 0.25, -S * 0.25, S * 1.25, S * 1.25), fill=255)
vig = vig.filter(ImageFilter.GaussianBlur(S * 0.08))
icon = Image.composite(icon, Image.new("RGBA", (S, S), (0, 0, 0, 255)), vig)
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle((0, 0, S - 1, S - 1), radius=S // 5, fill=255)
icon.putalpha(mask)
icon.save(os.path.join(OUT, "icon.png"))
print("wrote branding/: logo.png", big.size, "logo_card.png", card.size, "icon.png", icon.size)

# the app icon the game and its builds use (branding/ is hidden from Godot, so copies go in assets/ui)
icon.save(os.path.join(UI, "app_icon.png"))
icon.save(os.path.join(UI, "app_icon.ico"), sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
print("wrote assets/ui/app_icon.png and app_icon.ico")
