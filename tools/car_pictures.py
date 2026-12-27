"""Pictures for a car: tyre tread and sidewall without any maker's name, a number plate, plain sheets for the paint shader.
pytools python tools/car_pictures.py <gt|rally|offroad> <out_dir>"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter

car, out = sys.argv[1:3]
# radius and profile length in millimetres, how often the picture goes round the tyre, its size, where the tread begins and ends
TYRES = {"gt": (360, 420, 8, 512, 1024, 0.315, 0.685), "rally": (345, 470, 8, 512, 1024, 0.30, 0.70), "offroad": (472, 760, 8, 512, 1024, 0.31, 0.69)}
PLATES = {"gt": "GT  565 TT", "rally": "RV  510 TT", "offroad": "SIX  700"}

# the paint shader reads colour and paint mask from one sheet, shading/roughness/metal from another: here all paint, no picture
Image.new("RGBA", (8, 8), (255, 255, 255, 255)).save(f"{out}/body_color.png")
Image.new("RGB", (8, 8), (255, 76, 0)).save(f"{out}/body_orm.png")

# tyre: one part of a turn from left to right, inner bead (top) to outer bead; heights in millimetres
RADIUS, LENGTH, TURNS, W, H, A, B = TYRES[car]
u, v = np.meshgrid((np.arange(W) + 0.5) / W, (np.arange(H) + 0.5) / H)
t = (v - A) / (B - A)                  # 0 to 1 across the tread
h = np.zeros((H, W))
tread = (t > 0) & (t < 1)
def groove(mask, depth):
    global h
    h = np.where(tread & mask, np.minimum(h, -depth), h)
side = abs(t - 0.5) * 2
lean = lambda k, s: np.abs(((u * k + s * side) % 1) - 0.5)
if car == "gt":
    for at, wide in ((0.20, 0.050), (0.40, 0.055), (0.60, 0.055), (0.80, 0.050)): groove(abs(t - at) < wide / 2, 6.5)
    groove((side > 0.66) & (lean(5, 0.9) < 0.055), 5.0)          # shoulder blocks
    groove((side > 0.24) & (side < 0.56) & (lean(5, 1.5) < 0.045), 4.0)
    groove((side < 0.16) & (lean(10, 2.2) < 0.040) & (side > 0.02), 2.5)
    groove((side > 0.66) & (np.abs(((u * 5 + 0.5 + 0.9 * side) % 1) - 0.5) < 0.018), 2.0)
elif car == "rally":                   # gravel: separate blocks, five across, every other row shifted
    row = np.floor(t * 5)
    groove(abs(((t * 5) % 1) - 0.5) > 0.39, 10.0)
    groove(np.abs(((u * 7 + 0.5 * (row % 2) + 0.12 * (t * 5 % 1)) % 1) - 0.5) > 0.36, 10.0)
    groove(np.abs(((u * 7 + 0.5 * (row % 2) + 0.12 * (t * 5 % 1)) % 1) - 0.5) < 0.030, 3.0)
# sidewall: fine ribs near the shoulder, two raised rings, a smooth band between
for lo, hi in ((0.0, A), (B, 1.0)):
    s = (v - lo) / (hi - lo) if lo else 1 - v / A      # 0 at the shoulder, 1 at the bead
    wall = (v >= lo) & (v < hi)
    h = np.where(wall & (s > 0.10) & (s < 0.30), 0.45 * (np.sin(u * 2 * np.pi * 46 + s * 14) > 0), h)
    for ring in (0.36, 0.78): h = np.where(wall & (abs(s - ring) < 0.012), 0.9, h)
    h = np.where(wall & (s > 0.90), 1.6, h)
pad = np.hstack([h, h, h])
soft = gaussian_filter(pad, 1.1)[:, W:2 * W]
mm = 2 * np.pi * RADIUS / TURNS / W, LENGTH / H
dx = (np.roll(soft, -1, 1) - np.roll(soft, 1, 1)) / (2 * mm[0])
dy = np.gradient(soft, axis=0) / mm[1]
n = np.dstack([-dx, dy, np.ones_like(dx)])
n /= np.linalg.norm(n, axis=2, keepdims=True)
Image.fromarray(((n * 0.5 + 0.5) * 255).round().astype(np.uint8)).save(f"{out}/tyre_normal.png")
deep = gaussian_filter(pad, 5)[:, W:2 * W]
ao = np.clip(1 + (soft - np.maximum(deep, soft * 0.4)) * 0.05 + np.minimum(soft, 0) * 0.10, 0.18, 1)
Image.fromarray((ao * 255).astype(np.uint8)).save(f"{out}/tyre_ao.png")

def font(size): return ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", size)
def middle(p, x, y, text, size, color):
    box = p.textbbox((0, 0), text, font=font(size))
    p.text((x - (box[0] + box[2]) / 2, y - (box[1] + box[3]) / 2), text, font=font(size), fill=color)
plate = Image.new("RGB", (1024, 208), (8, 8, 9))
p = ImageDraw.Draw(plate)
p.rounded_rectangle((8, 8, 1016, 200), 26, fill=(212, 211, 204), outline=(26, 28, 34), width=8)
middle(p, 512, 104, PLATES[car], 158, (18, 20, 28))
plate.save(f"{out}/plate.png")

if car == "rally":                     # start number with bars trailing away, on a see-through ground
    art = Image.new("RGBA", (1024, 512), (235, 235, 232, 0))
    p = ImageDraw.Draw(art)
    for i, wide in enumerate((62, 46, 32, 20, 11)):
        x = 560 + i * 92
        p.polygon([(x + 70, 60), (x + 70 + wide, 60), (x - 70 + wide, 452), (x - 70, 452)], fill=(235, 235, 232, 255))
    p.rounded_rectangle((20, 20, 492, 492), 60, fill=(235, 235, 232, 255), outline=(14, 14, 16, 255), width=14)
    middle(p, 256, 262, "27", 380, (14, 14, 16, 255))
    art.save(f"{out}/number.png")
print("pictures written")
