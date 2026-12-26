"""Draws the Inkseal launcher icon: ink gradient, a signature stroke and a gold seal with a check mark.
Run from the app folder: python tool/make_icon.py  (writes android/app/src/main/res/mipmap-*/ic_launcher.png)"""
import math
from PIL import Image, ImageDraw, ImageFilter

S = 1024
navy, indigo, violet = (20, 27, 61), (61, 63, 176), (106, 63, 181)
gold, white = (217, 154, 30), (255, 255, 255)

def lerp(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))

# diagonal gradient background
bg = Image.new("RGB", (S, S))
px = bg.load()
for y in range(S):
    for x in range(S):
        t = (x + y) / (2 * S)
        px[x, y] = lerp(navy, indigo, t / 0.6) if t < 0.6 else lerp(indigo, violet, (t - 0.6) / 0.4)

# signature: a smooth cursive stroke, drawn thick with round ends
def curve(t):  # cursive loops: x briefly runs backwards, like handwriting
    x = 150 + 690 * t - 80 * math.sin(5 * math.pi * t)
    y = 470 - 120 * math.cos(5 * math.pi * t) * (1 - 0.4 * t) + 40 * t
    return x, y

layer = Image.new("RGBA", (S, S))
d = ImageDraw.Draw(layer)
for i in range(3001):  # overlapping round dots give a smooth, even stroke
    x, y = curve(i / 3000)
    d.ellipse([x - 15, y - 15, x + 15, y + 15], fill=white)
d.line([(170, 700), (640, 700)], fill=(255, 255, 255, 110), width=10)  # signing line

# gold seal with a check mark, bottom right
cx, cy, r = 735, 715, 150
d.ellipse([cx - r - 14, cy - r - 14, cx + r + 14, cy + r + 14], fill=(255, 255, 255, 60))
d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=gold)
d.line([(cx - 70, cy + 5), (cx - 18, cy + 58), (cx + 78, cy - 55)], fill=white, width=36, joint="curve")

shadow = layer.split()[3].filter(ImageFilter.GaussianBlur(18)).point(lambda a: a * 0.35)
icon = bg.convert("RGBA")
icon.paste((0, 0, 0, 255), (0, 14), shadow)
icon.alpha_composite(layer)

# rounded square mask
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=230, fill=255)
icon.putalpha(mask)

icon.save("tool/inkseal_icon_1024.png")
for folder, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    icon.resize((size, size), Image.LANCZOS).save(f"android/app/src/main/res/mipmap-{folder}/ic_launcher.png")
print("icon written")
