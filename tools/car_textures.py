"""Game textures for the supercar from the downloaded model: paint mask, metal/roughness, badges and number plate replaced.
pytools python tools/car_textures.py <model.glb> assets/cars/supercar"""
import io, json, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

src, out = sys.argv[1:3]
d = open(src, "rb").read()
n = struct.unpack("<I", d[12:16])[0]
j, blob = json.loads(d[20:20 + n]), d[20 + n + 8:]

def picture(k):
    v = j["bufferViews"][j["images"][k]["bufferView"]]
    o = v.get("byteOffset", 0)
    return Image.open(io.BytesIO(blob[o:o + v["byteLength"]]))

red = lambda k: picture(k).convert("RGB").getchannel("R")     # the shading pictures use the red channel only

diffuse, gloss = picture(3).convert("RGB"), picture(4).convert("RGBA")
W, H = diffuse.size                     # 4096 x 2048

# --- our own number plate and plain wheel caps
draw = ImageDraw.Draw(diffuse)
shine = ImageDraw.Draw(gloss)
x0, y0, x1, y1 = [int(v * s) for v, s in zip((289 / 1932, 271 / 1932, 441 / 1932, 459 / 1932), (W, H, W, H))]
plate = Image.new("RGB", (640, 400), (6, 6, 7))
p = ImageDraw.Draw(plate)
p.rounded_rectangle((26, 26, 614, 318), 26, fill=(205, 205, 200), outline=(30, 30, 34), width=8)
font = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", 140)
box = p.textbbox((0, 0), "GOBLIN", font=font)
p.text((320 - (box[0] + box[2]) / 2, 172 - (box[1] + box[3]) / 2), "GOBLIN", font=font, fill=(16, 18, 24))
diffuse.paste(plate.resize((x1 - x0, y1 - y0), Image.LANCZOS).transpose(Image.FLIP_TOP_BOTTOM), (x0, y0))   # the model shows this corner upside down
shine.rectangle((x0, y0, x1, y1), fill=(8, 8, 8, 120))
cap = [int(v) for v in (78 / 1932 * W, 266 / 1932 * H, 129 / 1932 * W, 386 / 1932 * H)]
draw.rectangle(cap, fill=(14, 14, 15))
shine.rectangle(cap, fill=(60, 60, 62, 190))

# hub rings and exhaust tips: dark steel instead of near white
for r, tone in (((8, 270, 79, 400), 70), ((605, 1155, 675, 1340), 120), ((660, 1615, 770, 1925), 120)):
    r = [int(r[0] / 1932 * W), int(r[1] / 1932 * H), int(r[2] / 1932 * W), int(r[3] / 1932 * H)]
    for im in (diffuse, gloss):
        c = im.crop(r)
        a = np.asarray(c, np.float32).copy()
        a[..., :3] *= tone / 255
        im.paste(Image.fromarray(a.astype(np.uint8), c.mode), r[:2])

dif = np.asarray(diffuse, np.float32) / 255
spe = np.asarray(gloss, np.float32) / 255
gls = spe[..., 3]
spe = spe[..., :3]
paint = ((spe[..., 1] > spe[..., 0] * 1.5) & (spe[..., 1] > spe[..., 2] * 1.8) & (spe[..., 1] > 0.3)).astype(np.float32)

# --- specular/gloss to metal/roughness
top_s, top_d = spe.max(2), dif.max(2)
metal = np.clip((top_s - 0.28) / 0.25, 0, 1) * (top_s > top_d)
color = dif * (1 - metal[..., None]) + spe * metal[..., None]
color = np.where(paint[..., None] > 0.5, 0.8, color)
rough = np.clip(1 - gls, 0.06, 1)
Image.fromarray((np.dstack([color, paint]) * 255).round().astype(np.uint8), "RGBA").save(f"{out}/body_color.png")
shading = np.asarray(red(5), np.float32).copy()
for u0, u1, v0, v1 in ((0.1658, 0.1724, 0.4180, 0.4247), (0.1664, 0.1727, 0.8497, 0.8570), (0.4283, 0.4346, 0.6313, 0.6432), (0.8140, 0.8250, 0.4482, 0.4743)):
    # imprints of the removed badges: bridge each row from its left to its right side
    a, b, c, e = int(u0 * W) - 14, int(u1 * W) + 14, int(v0 * H) - 10, int(v1 * H) + 10
    t = np.linspace(0, 1, b - a)[None]
    shading[c:e, a:b] = shading[c:e, a - 3:a].mean(1)[:, None] * (1 - t) + shading[c:e, b:b + 3].mean(1)[:, None] * t
ao = Image.fromarray(shading.astype(np.uint8)).resize((W // 2, H // 2), Image.LANCZOS)
half = lambda a: np.asarray(Image.fromarray((a * 255).astype(np.uint8)).resize((W // 2, H // 2), Image.BOX))
Image.fromarray(np.dstack([np.asarray(ao), half(rough), half(metal * (1 - paint))])).save(f"{out}/body_orm.png")
picture(1).convert("RGB").save(f"{out}/tyre_normal.png")
shade = red(8).point(lambda v: 255 - v)
Image.merge("RGBA", (Image.new("L", shade.size, 0),) * 3 + (shade,)).save(f"{out}/ground_shade.png")
red(2).save(f"{out}/tyre_ao.png")
print("paint covers %.1f%% of the sheet" % (paint.mean() * 100), "gloss range", gls.min(), gls.max())
