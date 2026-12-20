"""Draw the mouse cursor: a rotting zombie hand pointing up-left, finger tip = click point.

Run from the project folder: python3 tools/make_cursor.py  ->  assets/ui/cursor.png (32x32)
"""
from PIL import Image

# 16x16 pixel art, scaled x2. Click point is the tip of the finger (top-left).
ART = [
    "..##............",
    ".#nn#...........",
    ".#gg#...........",
    ".#gd#...........",
    ".#gg#.##........",
    ".#gg##gg#.##....",
    ".#gg#gg#d#gg#...",
    ".#ggggggggdg##..",
    "##gggwggggggdd#.",
    "#ggggwwggggddd#.",
    "#gggggggggggdd#.",
    ".#ggggggggggd#..",
    "..#gggdggggdd#..",
    "...#ggggggdd#...",
    "...#bbbbbbbb#...",
    "...#bcbbbcbb#...",
]
COL = {
    "#": (26, 22, 18, 255),     # outline
    "g": (138, 160, 96, 255),   # dead skin
    "d": (94, 122, 62, 255),    # shade
    "w": (122, 42, 34, 255),    # wound
    "n": (201, 196, 184, 255),  # broken nail
    "b": (90, 70, 52, 255),     # torn sleeve
    "c": (60, 46, 34, 255),     # sleeve rip
}

img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
for y, row in enumerate(ART):
    for x, ch in enumerate(row):
        if ch in COL:
            img.putpixel((x, y), COL[ch])
img.resize((32, 32), Image.NEAREST).save("assets/ui/cursor.png")
print("assets/ui/cursor.png  hotspot (5, 2)")
