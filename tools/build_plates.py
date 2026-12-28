"""Draws the bikes' number plates: python tools/build_plates.py (needs Pillow; writes assets/cars/<bike>/plate.png)."""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "cars")
W, H = 680, 480
for bike, rows in {"s1000rr": ("RR", "207"), "ninja": ("H2", "228")}.items():
    im = Image.new("RGB", (W, H), (196, 196, 190)); g = ImageDraw.Draw(im)
    g.rounded_rectangle((8, 8, W - 9, H - 9), 34, outline=(18, 20, 26), width=9)
    for text, y, size in ((rows[0], 138, 190), (rows[1], 330, 230)):
        font = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", size); b = g.textbbox((0, 0), text, font=font)
        g.text((W / 2 - (b[0] + b[2]) / 2, y - (b[1] + b[3]) / 2), text, font=font, fill=(16, 18, 26))
    for x in (120, W - 120): g.ellipse((x - 13, 45, x + 13, 71), fill=(90, 90, 88)); g.ellipse((x - 6, 52, x + 6, 64), fill=(40, 40, 40))      # screws
    im.save(os.path.join(ROOT, bike, "plate.png"))
