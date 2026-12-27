"""Turns the downloaded coupe into the game's rally car: badges off, raised on gravel wheels, lamp pod, roof scoop, rear wing, skid plate, mud flaps, roll cage, start numbers.
blender -b --factory-startup --disable-autoexec -P tools/prepare_rally.py -- <model.blend> assets/cars/rally/rally.glb [draft]"""
import math, os, sys
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from car_parts import add, box, dial_screen, disc, join, steering_wheel, tube
from car_build import beam_down, finish, lathe, lighter, loose, make, plate_uv, read, sticker, tree_of

src, out = sys.argv[sys.argv.index("--") + 1:][:2]
S = 0.025              # moves the model so that its origin lies under the physics car's centre of gravity
UP = 0.095             # how much higher the body sits: 1 cm from the download's own zero, the rest for gravel
R, HALF = 0.345, 0.1175          # tyre: radius, half width
TRACK = 0.83           # middle of the wheels to the middle of the car
RIM = 0.76             # the download's 20 inch wheels, discs and brakes shrink to 16 inch
AXLES = {"F": (1.324, 0.355), "R": (-1.370, 0.350)}        # in the download: how far ahead, how high

bpy.ops.wm.open_mainfile(filepath=src, load_ui=False, use_scripts=False)
old = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
for o in list(bpy.data.objects):
    if o.type != "MESH": bpy.data.objects.remove(o)
for o in old.values(): o.name = "old " + o.name        # frees the names for the new parts
for m in list(bpy.data.materials): m.name = "old " + m.name

# --- what every piece becomes: material and share of its triangles, or nothing. Places are those of the download (x right, y ahead, z up).
DARK = {"plasticblackB": .18, "black": .3, "carbon": .26, "metal_def": .15}
CABIN = ("plastic_int", "leather", "leathera", "col", "int", "intB", "silver")
def kind(name, lo, hi, count):
    mid, size = (lo + hi) / 2, hi - lo
    wheel = 0.75 < abs(mid[0]) < 0.95 and mid[2] < 0.6 and min(abs(mid[1] - AXLES["F"][0]), abs(mid[1] - AXLES["R"][0])) < 0.3 and size.max() < 0.5
    column = -0.56 < mid[0] < -0.14 and 0.03 < lo[1] and hi[1] < 0.31 and lo[2] > 0.6 and hi[2] < 1.0
    if name in ("logo", "logo_wh", "grey"): return None
    if size.max() < 0.22 and -0.50 < mid[0] < -0.21 and 0.20 < mid[1] < 0.36 and 0.80 < mid[2] < 0.97: return None      # rings round the old instrument
    if name == "carpaint":
        if hi[2] < 0.40 and mid[1] < -1.7: return None                    # the road car's diffuser
        return "body", 0.05 if count < 2000 and size.max() < 0.05 else 0.33 if count > 6000 else 0.28
    if wheel:
        if name == "chrome_brushed_brakedisc": return "disc", 0.2
        if name == "brakecaliper": return "caliper", 0.05 if count > 3000 else 0.15
        if name == "metal_dark": return "bell", 0.3
        return None                                                       # hundreds of tiny bolts
    if name == "chrome": return None if abs(mid[0]) < 0.45 and mid[1] < -2 else ("metal", 0.25)      # lettering
    if name == "metal_dark": return "trim", 0.12                          # the grille
    if name == "plasticGlossy": return "gloss", 0.25 if abs(mid[1]) > 0.5 else 0.12
    if name == "taillight": return "brake_light", 0.3
    if name == "glass_red": return "red_cover", 0.15
    if name == "plasticblack": return "trim", 0.15
    if name == "glass_clear": return ("cover", 0.3) if count > 2000 else None
    if name in ("glassdark", "glass_dark"): return "glass", 0.18
    if name == "carbon": return "weave", DARK[name]
    if name in DARK: return "trim", DARK[name]
    if name == "glass_lens": return ("head_light", 0.3) if mid[1] > 1 else None
    if name in ("hadlightlez", "glass_lens_bumpA"): return "head_light", 0.2
    if name == "darkplastic": return "lamp", 0.3
    if name == "plasticblackD": return ("lamp", 0.25) if mid[1] > 1 else ("cabin black", 0.3)
    if name == "reflect":
        if mid[2] > 0.92: return "mirror", 0.3
        return ("lamp", 0.08) if mid[1] > 1 else ("metal", 0.08)
    if name == "plastic_int":
        if column and size[0] < 0.12: return None                         # the ring round the old instrument
        return "cabin black", 0.15
    if name == "leather": return None if column else ("cabin suede" if size[1] < 0.6 and size[2] > 0.1 and abs(mid[0]) < 0.6 else "cabin leather", 0.30 if count > 3000 else 0.25)
    if name == "leathera": return "cabin suede", 0.25
    if name == "col": return "cabin carbon", 0.3
    if name == "int": return None
    if name == "intB":
        if lo[1] > 0.28 and mid[0] < -0.15: return None                   # the old instruments
        if mid[1] > 0.27: return "cabin screen_off", 1
        return ("cabin metal", 0.4) if 300 < count < 1000 and mid[1] > 0.16 else ("cabin black", 0.4)
    if name == "silver": return None if column else ("cabin metal", 0.35)
    raise SystemExit("no rule for " + name)

NODE = {"glass": "Glass", "cover": "Glass", "red_cover": "Glass", "head_light": "Lights_Head", "brake_light": "Lights_Brake"}
groups, brakes, gone = {}, {}, 0
V, N, K, names = read(old["body"], (0, 0, 0))
for i, name in enumerate(names):
    v, n = V[K == i], N[K == i]
    if not len(v): continue
    piece = loose(v)
    for p in range(piece.max() + 1):
        s = piece == p
        q = v[s].reshape(-1, 3)
        k = kind(name, q.min(0), q.max(0), int(s.sum()))
        if k is None:
            gone += 1
            continue
        a, b = lighter(v[s], n[s], k[1])
        if k[0] in ("disc", "caliper", "bell"):
            corner = ("F" if a[..., 1].mean() > 0 else "R") + ("R" if a[..., 0].mean() > 0 else "L")
            brakes.setdefault((corner, k[0]), []).append((a, b))
            continue
        node = "Interior" if k[0].startswith("cabin ") else NODE.get(k[0], "Body")
        groups.setdefault((node, k[0].removeprefix("cabin ")), []).append((a + (0, S, UP), b))
print("PIECES LEFT OUT (badges, bolts, diffuser, old instruments)", gone)

all_of = lambda node: [(np.concatenate([x[0] for x in g]), np.concatenate([x[1] for x in g]), None, k) for (where, k), g in groups.items() if where == node]
P = lambda x, y, z: (x, y + S, z + UP)
skin = tree_of(np.concatenate([g[0] for g in groups["Body", "body"]] + [g[0] for g in groups["Body", "weave"]]))
top = lambda x, y: beam_down(skin, x, y + S)
turn = lambda a, axis: Matrix.Rotation(math.radians(a), 4, axis)

# --- body with everything a gravel rally asks for
body = make("shell", all_of("Body"))
box((1.12, 0.78, 0.010), P(0, 1.70, 0.105), "metal", 0.004, turn(3.5, "X"))                             # skid plate
for x in (-0.36, -0.12, 0.12, 0.36): box((0.020, 0.70, 0.012), P(x, 1.70, 0.098), "metal", 0.004, turn(3.5, "X"))
box((1.30, 0.02, 0.22), P(0, -2.02, 0.32), "trim", 0.004, turn(-20, "X"))                                # closes the gap of the diffuser
box((1.10, 0.50, 0.012), P(0, -1.80, 0.20), "metal", 0.004, turn(-8, "X"))
for side in (-1, 1):
    box((0.25, 0.008, 0.30), (side * 0.835, 0.955, 0.235), "red", 0.003, turn(4, "X"))                   # mud flaps
    box((0.27, 0.008, 0.31), (side * 0.835, -1.770, 0.245), "red", 0.003, turn(4, "X"))
    tube([P(side * 0.46, 2.12, 0.40), P(side * 0.46, 2.23, 0.40), P(side * 0.46, 2.23, 0.34), P(side * 0.46, 2.12, 0.34)], 0.008, "red")       # towing eyes
    tube([P(side * 0.40, -2.10, 0.33), P(side * 0.40, -2.22, 0.33), P(side * 0.40, -2.22, 0.27), P(side * 0.40, -2.10, 0.27)], 0.008, "red")
    box((0.014, 0.10, 0.030), P(side * 0.41, 1.02, 0), "metal", 0.003).location.z = top(side * 0.41, 1.02) - UP + 0.006                         # bonnet catches
# roof scoop
zr = top(0, -0.30)
box((0.44, 0.40, 0.052), (0, -0.34 + S, zr + 0.022), "weave", 0.016, turn(3, "X"))
box((0.38, 0.012, 0.034), (0, -0.140 + S, zr + 0.026), "trim", 0.004, turn(3, "X"))
for x in (-0.10, 0.10): box((0.008, 0.02, 0.036), (x, -0.134 + S, zr + 0.026), "weave", 0.002)
for x in (-0.36, 0.36): tube([(x, -0.75 + S, top(x, -0.75) - 0.01), (x, -0.79 + S, top(x, -0.75) + 0.26)], [0.004, 0.0015], "black", sides=6)   # aerials
# rear wing
wing_z, wing_y = 1.215 + UP, -1.99 + S
def plane(y, z, chord, tilt, half):
    bm = bmesh.new(); rows = []
    for x in np.linspace(-half, half, 13):
        ring = []
        for i in range(20):
            a = i / 20 * math.tau
            px = 0.5 * math.cos(a); th = 0.075 * math.sin(a) * (1 - 0.55 * -px)                          # thick in front, thin behind
            ring.append(bm.verts.new((x, px * chord, th * chord + 0.05 * chord * (4 * px * px - 1))))
        rows.append(ring)
    for r0, r1 in zip(rows, rows[1:]):
        for q in range(20): bm.faces.new((r0[q], r0[(q + 1) % 20], r1[(q + 1) % 20], r1[q]))
    bm.faces.new(rows[0]); bm.faces.new(rows[-1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    add(bm, "weave", True, Matrix.Translation((0, y, z)) @ turn(tilt, "X"))
plane(wing_y, wing_z, 0.27, 7, 0.74); plane(wing_y - 0.165, wing_z + 0.055, 0.11, 24, 0.74)
for side in (-1, 1):
    box((0.010, 0.36, 0.20), (side * 0.745, wing_y - 0.03, wing_z + 0.005), "weave", 0.004)
    foot = top(side * 0.42, -1.90)
    box((0.012, 0.16, wing_z - foot + 0.03), (side * 0.42, wing_y + 0.04, (wing_z + foot) / 2 - 0.02), "weave", 0.004, turn(-8, "X"))
# lamp pod on the bonnet
pod_y = 1.80
pod_z = max(top(x, pod_y) for x in (0, 0.2, 0.4)) + 0.095
tube([(x, pod_y + S - 0.045 - abs(x) * 0.12, pod_z - 0.055) for x in np.linspace(-0.55, 0.55, 9)], 0.014, "black")
lamps = [(x, pod_y + S - abs(x) * 0.12, pod_z) for x in (-0.43, -0.15, 0.15, 0.43)]
for x, y, z in lamps:
    tube([(x, y - 0.085, z), (x, y - 0.07, z), (x, y - 0.03, z), (x, y + 0.012, z)], [0.030, 0.062, 0.090, 0.094], "gloss", sides=36)
    tube([(x + math.cos(a / 40 * math.tau) * 0.090, y + 0.014, z + math.sin(a / 40 * math.tau) * 0.090) for a in range(40)], 0.006, "metal", closed=True, sides=8)
    box((0.02, 0.02, 0.10), (x, y - 0.045, z - 0.08), "black", 0.004)
# start numbers on doors and bonnet, plates
number = []
for side in (-1, 1):                    # the bars trail behind the number on both sides
    number.append(sticker(skin, P(side * 1.30, 0.11, 0.56), (0, side, 0), (0, 0, 1), (0.48, 0.44), "number", (16, 14), uv=(0, 0, 0.5, 1)))
    number.append(sticker(skin, P(side * 1.30, -0.37, 0.56), (0, side, 0), (0, 0, 1), (0.48, 0.44), "number", (16, 14), uv=(0.5, 0, 1, 1) if side < 0 else (1, 0, 0.5, 1)))
number.append(sticker(skin, P(0.40, 1.22, 1.15), (1, 0, 0), (0, 1, 0), (0.30, 0.27), "number", (14, 12), uv=(0.02, 0.03, 0.48, 0.97)))
half = [np.array([[(-0.26, 0, -0.053), (0.26, 0, -0.053), (0.26, 0, 0.053)], [(-0.26, 0, -0.053), (0.26, 0, 0.053), (-0.26, 0, 0.053)]])]
back = half[0] + P(0, -2.215, 0.475)
number.append((back, np.tile((0.0, -1.0, 0.0), (2, 3, 1)), plate_uv(back), "plate"))
stickers = make("stickers", number)
join("Body", [body, stickers])

make("Glass", all_of("Glass") )
lights = make("lights", all_of("Lights_Head"))
for x, y, z in lamps: disc(0.087, 0.012, (x, y + 0.014, z), "head_light", "Y")
join("Lights_Head", [lights])
make("Lights_Brake", all_of("Lights_Brake"))

# --- wheels
ri = 0.285 * RIM
half_profile = [(ri - 0.004, 0.80), (ri + 0.008, 0.92), (ri + 0.050, 1.0), (R - 0.040, 0.985), (R - 0.014, 0.945), (R, 0.86), (R, 0.45)]
SECTION = [(r, -o * HALF) for r, o in half_profile] + [(R, 0.0)] + [(r, o * HALF) for r, o in half_profile[::-1]]
BARREL = [(ri + 0.004, 0.100), (ri + 0.004, 0.108), (ri - 0.005, 0.108), (ri - 0.010, 0.100), (ri - 0.013, 0.050), (ri - 0.021, 0.016), (ri - 0.022, -0.072), (ri - 0.011, -0.098), (ri + 0.004, -0.101)]
hubs = {}
IN = 0.98 - (TRACK + HALF - 0.010)          # how far everything moves inwards with the narrower wheels
for code, name in (("FL", "flt"), ("FR", "frt"), ("RL", "blt"), ("RR", "brt")):
    s = -1 if code[1] == "L" else 1
    ahead, high = AXLES[code[0]]
    hub = np.array([s * TRACK, ahead + S, R])
    hubs[code] = hub
    def placed(v): return np.stack([v[..., 0] - s * IN, (v[..., 1] - ahead) * RIM + hub[1], (v[..., 2] - high) * RIM + R], -1)
    v, n, k, names = read(old[name], (0, 0, 0))
    items = []
    for i, m in enumerate(names):
        if m in ("tire", "logo_wh"): continue
        g = k == i
        piece = loose(v[g])
        for p in range(piece.max() + 1):
            q = piece == p
            if m == "rimDark" and 1000 < q.sum() < 5000: continue           # its barrel; a deeper one is turned below
            a, b = lighter(v[g][q], n[g][q], 0.13 if q.sum() > 5000 else 0.3)
            items.append((placed(a), b, None, "rim" if q.sum() > 5000 else "metal"))
    for what, m in (("disc", "disc"), ("bell", "metal")):
        for a, b in brakes.get((code, what), []): items.append((placed(a), b, None, m))
    for points, m, tile in ((SECTION, "tyre", 8), (BARREL, "rim", 0)):
        a, b, uv, m = lathe(points, m, s, tile)
        items.append((a + hub, b, uv, m))
    cap = lathe([(0.0005, 0.086), (0.020, 0.086), (0.026, 0.080), (0.027, 0.060)], "gloss", s, 0, 24)
    items.append((cap[0] + hub, cap[1], None, "gloss"))
    make("Wheel_" + code, items, hub)
    a = np.concatenate([placed(x[0]) for x in brakes[code, "caliper"]]); b = np.concatenate([x[1] for x in brakes[code, "caliper"]])
    make("Caliper_" + code, [(a, b, None, "red")], hub)

# --- cabin: the download's own, with cage, harnesses, levers
shell = make("cabin", all_of("Interior"))
cage = lambda pts, r=0.019: tube([P(*p) for p in pts], r, "lamp", sides=12)
cage([(-0.60, -0.70, 0.32), (-0.615, -0.70, 0.86), (-0.50, -0.70, 1.10), (-0.42, -0.70, 1.135), (0.42, -0.70, 1.135), (0.50, -0.70, 1.10), (0.615, -0.70, 0.86), (0.60, -0.70, 0.32)], 0.021)
cage([(-0.55, -0.70, 0.98), (0.55, -0.70, 0.40)]); cage([(0.55, -0.70, 0.98), (-0.55, -0.70, 0.40)])
cage([(-0.49, -0.14, 1.130), (0.49, -0.14, 1.130)])
for side in (-1, 1):
    cage([(side * 0.44, -0.70, 1.135), (side * 0.50, -0.02, 1.128), (side * 0.635, 0.56, 0.90), (side * 0.635, 0.60, 0.50)])
    cage([(side * 0.42, -0.70, 1.12), (side * 0.42, -1.20, 0.82)])
    cage([(side * 0.625, -0.69, 0.66), (side * 0.635, 0.58, 0.44)], 0.016); cage([(side * 0.625, -0.69, 0.42), (side * 0.635, 0.58, 0.64)], 0.016)
    for q in (-0.075, 0.075):                                             # harnesses
        tube([P(side * 0.365 + q * 0.7, -0.76, 0.93), P(side * 0.365 + q, -0.60, 0.88), P(side * 0.365 + q * 1.1, -0.52, 0.66), P(side * 0.365 + q * 0.9, -0.43, 0.42)], 0.024, "red", flat=0.12)
tube([P(-0.055, 0.13, 0.50), P(-0.085, 0.13, 0.66), P(-0.105, 0.13, 0.79)], [0.012, 0.010, 0.010], "metal")      # sequential lever
tube([P(-0.103, 0.13, 0.775), P(-0.107, 0.13, 0.80), P(-0.111, 0.13, 0.835), P(-0.113, 0.13, 0.845)], [0.012, 0.022, 0.021, 0.010], "black")
tube([P(-0.005, 0.10, 0.50), P(-0.020, 0.09, 0.64), P(-0.030, 0.07, 0.80)], [0.012, 0.011, 0.011], "metal")      # hydraulic handbrake
tube([P(-0.026, 0.078, 0.70), P(-0.030, 0.07, 0.81)], 0.017, "red")
tube([P(0.0, -0.62, 0.50), P(0.0, -0.62, 0.74)], 0.045, "red", sides=20); disc(0.018, 0.05, P(0.0, -0.62, 0.765), "black")       # extinguisher
join("Interior", [shell])
steering_wheel(P(-0.355, 0.10, 0.730), 21)
dial_screen(P(-0.355, 0.315, 0.900), 12, (0.116, 0.034))

for o in old.values(): bpy.data.objects.remove(o)
parts = finish(out)
count = sum(len(p.vertices) - 2 for o in parts.values() for p in o.data.polygons)
print("HUBS", {k: v.round(3).tolist() for k, v in hubs.items()}, "BODY", np.array(parts["Body"].bound_box).min(0).round(3), np.array(parts["Body"].bound_box).max(0).round(3), "TRIANGLES", count)
print("DONE")
