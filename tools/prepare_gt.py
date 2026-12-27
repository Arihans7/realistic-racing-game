"""Turns the downloaded coupe into the game's GT: badges off, far fewer triangles, named materials, own tyres, a finished cockpit, baked shading.
blender -b --factory-startup -P tools/prepare_gt.py -- <model.glb> assets/cars/gt/gt.glb"""
import math, os, sys
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from car_parts import add, box, dial_screen, disc, join, steering_wheel, tube
from car_build import finish, lathe, lighter, loose, make, plate_uv, read

src, out = sys.argv[sys.argv.index("--") + 1:]
S = -0.0637            # moves the model so that its origin lies under the physics car's centre of gravity
UP = 0.005             # the tyres of the download stand this far below its zero
AT = (0, S, UP)
TYRE = (0.36, 0.150)   # radius, half width

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
old = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
for o in old.values(): o.name = "old " + o.name        # frees the names for the new parts
for m in list(bpy.data.materials): m.name = "old " + m.name

# --- what every piece of the download becomes: node and material, or nothing
PLAIN = {"CarpaintMetallicBlack": "body", "CarbonFiberBlack": "weave", "CarbonFiberBlackmatte": "weave", "CarpaintGlossBlack": "gloss", "CarpaintMatteBlack": "trim", "blackmatt2b": "trim",
    "mattblack": "trim", "PianoBlack": "trim", "gloassygreyishblackmat": "trim", "CarpaintMetallicDarkGrey": "lamp", "headlight": "head_light", "whitemat": "head_light", "PlasticGlassRed": "red_cover",
    "redg": "brake_light", "taillight": "brake_light", "PlasticGlassWhitewindshield": "glass", "plate": "plate"}
NODE = {"glass": "Glass", "cover": "Glass", "red_cover": "Glass", "head_light": "Lights_Head", "brake_light": "Lights_Brake", "seat": "Interior", "leather": "Interior", "carpet": "Interior"}

def kind(name, lo, hi, count):
    mid, size = (lo + hi) / 2, hi - lo
    if name.startswith("redlogo"): return None
    if name in PLAIN: return PLAIN[name]
    wing = mid[2] > 1.18 and mid[1] < -2.0
    trim = abs(mid[0]) > 0.5 and size[1] > 0.4 and mid[2] > 0.9
    if name == "chrome_b":
        if size[0] > 1: return "glass"                              # the rear window
        if trim: return "gloss"
        return "metal" if abs(mid[1] + 0.33 - S) < 0.05 and mid[2] > 0.95 else None     # headrest posts; everything else is a badge
    if name == "chrome_a":
        if wing: return "weave"
        if trim: return "gloss"
        return "mirror" if abs(mid[0]) > 0.84 and mid[2] > 0.9 else "metal"
    if name == "goldstripe": return "weave" if wing else "gloss" if size.max() < 0.06 else "accent"      # the small ones are parking sensors
    if name == "gloassywhitemat": return "metal" if wing else ("head_light" if mid[1] > 0 else "accent")
    if name == "PlasticGlassWhite": return "cover" if size[1] > 0.4 else ("brake_light" if mid[1] < 0 else "head_light")
    if name == "Leather_all":
        if size[2] > 0.28 and mid[1] > 0.4 and size[0] < 0.5: return None      # its plain steering wheel
        return "seat" if size[0] < 0.6 else "leather"
    raise SystemExit("no rule for " + name)

def share(name, n):
    if name in ("CarpaintMatteBlack", "blackmatt2b") and n > 10000: return (4000 if n > 80000 else 2000 if n > 50000 else 1200) / n
    if name in ("blackmatt2b", "PlasticGlassRed", "redg", "CarbonFiberBlack") and n > 300: return 0.22 if name != "blackmatt2b" else 0.32
    if name in ("redg", "CarpaintMetallicDarkGrey", "chrome_a", "whitemat", "goldstripe", "gloassywhitemat"): return 0.3 if n > 300 else 0.5
    return 0.45 if n > 1500 else 0.6 if n > 500 else 1

groups, gone, cabin = {}, 0, None
V, N, K, names = read(old["Body"], AT)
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
        a, b = lighter(v[s], n[s], share(name, int(s.sum())) if name != "Leather_all" else 1)
        if k == "plate": a = a + (0, -0.014, 0)          # clear of the boot lid
        if k == "leather":
            cabin = a
            face = np.cross(a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]); face /= np.linalg.norm(face, axis=1, keepdims=True) + 1e-12
            floor = (a.mean(1)[:, 2] < 0.36) & (abs(face[:, 2]) > 0.6)
            groups.setdefault(("Interior", "carpet"), []).append((a[floor], b[floor]))
            a, b = a[~floor], b[~floor]
        groups.setdefault((NODE.get(k, "Body"), k), []).append((a, b))
print("PIECES LEFT OUT (badges, plain steering wheel)", gone)

for node in ("Body", "Glass", "Lights_Head", "Lights_Brake", "Interior"):
    items = []
    for (where, k), g in groups.items():
        if where != node: continue
        v, n = np.concatenate([x[0] for x in g]), np.concatenate([x[1] for x in g])
        items.append((v, n, plate_uv(v) if k == "plate" else None, k))
    o = make(node if node != "Interior" else "shell", items)
    if node == "Interior": shell = o
    if node == "Body":        # dark panels behind the grilles, or the road shows through the bumpers
        for w, h, x, y, z in ((1.20, 0.22, 0, 2.03, 0.35), (0.84, 0.13, 0, 2.03, 0.615), (0.42, 0.14, -0.26, -2.20, 0.36), (0.42, 0.14, 0.26, -2.20, 0.36)):
            box((w, 0.02, h), (x, y + S, z), "trim", 0)
        join("Body", [o])

# the download has no roof lining, so from inside the roof would be see-through: its underside, turned over
v, n = (np.concatenate([g[q] for k in ("weave", "body") for g in groups[("Body", k)]]) for q in (0, 1))
mid = v.mean(1)
over = (mid[:, 2] > 1.20) & (abs(mid[:, 0]) < 0.66) & (mid[:, 1] > -1.15) & (mid[:, 1] < 0.35) & (n.mean(1)[:, 2] > 0.5)
sill = (mid[:, 2] > 0.70) & (mid[:, 2] < 1.02) & (abs(mid[:, 0]) > 0.60) & (mid[:, 1] > -1.15) & (mid[:, 1] < 0.62) & (abs(n.mean(1)[:, 0]) > 0.4)      # and so would the doors below the windows
inward = np.where(mid[sill][:, :1] > 0, -0.006, 0.006)[:, None] * (1, 0, 0)
lining = make("lining", [((v[over] + (0, 0, -0.018))[:, ::-1], -n[over][:, ::-1], None, "suede"), ((v[sill] + inward)[:, ::-1], -n[sill][:, ::-1], None, "leather")])

# --- wheels: the download's spokes, bolts and discs; tyre and rim barrel turned here
R, HALF = TYRE
SECTION = [(0.256, -0.118), (0.268, -0.136), (0.306, -HALF), (0.336, -0.146), (R - 0.004, -0.126), (R, -0.085), (R, 0.0), (R, 0.085), (R - 0.004, 0.126), (0.336, 0.146), (0.306, HALF), (0.268, 0.136), (0.256, 0.118)]
BARREL = [(0.262, 0.124), (0.262, 0.134), (0.254, 0.134), (0.249, 0.126), (0.247, 0.060), (0.236, 0.020), (0.234, -0.090), (0.246, -0.124), (0.262, -0.128)]
hubs = {}
for code, end, s, rotor in (("FL", "Ft.L", -1, "012.001"), ("FR", "Ft.R", 1, "012"), ("RL", "Bk.L", -1, "007.001"), ("RR", "Bk.R", 1, "007")):
    v, n, k, names = read(old["Wheel." + end], AT)
    q = v.reshape(-1, 3)
    lo, hi = q.min(0), q.max(0)
    outer = 1.022 if code[0] == "F" else 1.069
    hub = np.array([s * (outer - HALF), (lo[1] + hi[1]) / 2, R])
    hubs[code] = hub
    items = []
    for name, m in (("CarpaintMetallicGoldenYellow", "rim"), ("chrome_a", "metal"), ("blackglossmat", "gloss")):
        g = k == names.index(name)
        a, b = lighter(v[g], n[g], 0.45 if g.sum() > 500 else 1)
        items.append((a, b, None, m))
    v, n, _, _ = read(old["Nissan GTR R35 Nismo-" + rotor], AT)
    items.append((v, n, None, "disc"))
    for points, m, tile in ((SECTION, "tyre", 8), (BARREL, "rim", 0)):
        a, b, uv, m = lathe(points, m, s, tile)
        items.append((a + hub, b, uv, m))
    make("Wheel_" + code, items, hub)
    v, n, _, _ = read(old["WheelBrake." + end], AT)
    make("Caliper_" + code, [(v, n, None, "red")], hub)

# --- cockpit
DX = -0.355
def Y(v): return v + S
tree = BVHTree.FromPolygons(cabin.reshape(-1, 3).tolist(), np.arange(len(cabin) * 3).reshape(-1, 3).tolist())
def ahead(x, z):       # how far ahead the dashboard is at this place
    hit = tree.ray_cast(Vector((x, Y(0.0), z)), Vector((0, 1, 0)))
    return hit[0].y if hit[0] else Y(0.56)
def beside(side, y, z):
    hit = tree.ray_cast(Vector((side * 0.3, y, z)), Vector((side, 0, 0)))
    return abs(hit[0].x) if hit[0] else 0.72

# instrument hood
arc = [(math.cos(math.pi * i / 16) * 0.180, math.sin(math.pi * i / 16) ** 0.55 * 0.098) for i in range(17)]
bm = bmesh.new()
rows = []
for yy, grow, lift in ((0.470, 1.0, 0.0), (0.480, 1.04, 0.004), (0.58, 1.05, 0.004), (0.70, 0.95, -0.030)):
    rows.append([bm.verts.new((DX + hx * grow, Y(yy), 0.902 + hz * grow + lift)) for hx, hz in arc])
rows.insert(0, [bm.verts.new((DX + hx * 0.95, Y(0.475), 0.902 + hz * 0.94)) for hx, hz in arc])
rows.insert(0, [bm.verts.new((DX + hx * 0.91, Y(0.530), 0.902 + hz * 0.91)) for hx, hz in arc])
for r0, r1 in zip(rows, rows[1:]):
    for q in range(16): bm.faces.new((r0[q], r0[q + 1], r1[q + 1], r1[q]))
bm.faces.new(rows[0])
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
add(bm, "suede")
box((0.37, 0.10, 0.026), (DX, Y(0.52), 0.896), "leather", 0.010)
# vents, trim strips, middle screen, switches
for vx in (-0.635, -0.075, 0.075, 0.60):
    at = ahead(vx, 0.875)
    turn = Matrix.Rotation(math.radians(84), 4, "X")
    disc(0.043, 0.03, None, "metal", m=Matrix.Translation((vx, at - 0.002, 0.875)) @ turn)
    disc(0.036, 0.034, None, "black", m=Matrix.Translation((vx, at - 0.004, 0.875)) @ turn)
    for q in (-0.018, 0.0, 0.018): box((0.066, 0.006, 0.004), (vx, at - 0.022, 0.875 + q), "metal", 0.001)
box((0.34, 0.012, 0.050), (0.345, ahead(0.345, 0.875) - 0.002, 0.875), "carbon", 0.004)
box((0.40, 0.010, 0.008), (0.345, ahead(0.345, 0.835) - 0.003, 0.838), "metal", 0.003)
box((0.225, 0.016, 0.130), (0.0, ahead(0, 0.77) - 0.006, 0.765), "black", 0.006, Matrix.Rotation(math.radians(-6), 4, "X"))
box((0.205, 0.004, 0.112), (0.0, ahead(0, 0.77) - 0.0155, 0.765), "screen_off", 0.0, Matrix.Rotation(math.radians(-6), 4, "X"))
for q in range(3):
    at = ahead(0, 0.655)
    disc(0.021, 0.022, None, "metal", m=Matrix.Translation(((q - 1) * 0.062, at - 0.008, 0.655)) @ Matrix.Rotation(math.radians(90), 4, "X"))
    disc(0.015, 0.026, None, "black", m=Matrix.Translation(((q - 1) * 0.062, at - 0.009, 0.655)) @ Matrix.Rotation(math.radians(90), 4, "X"))
# console: gear lever, start button, handbrake
box((0.115, 0.34, 0.012), (0, Y(0.20), 0.478), "carbon", 0.004, Matrix.Rotation(math.radians(5), 4, "X"))
disc(0.036, 0.014, (0, Y(0.24), 0.490), "metal")
tube([(0, Y(0.24), 0.49), (0, Y(0.236), 0.53), (0, Y(0.228), 0.575)], [0.028, 0.013, 0.010], "suede")
tube([(0, Y(0.230), 0.565), (0, Y(0.226), 0.585), (0, Y(0.222), 0.610), (0, Y(0.220), 0.622)], [0.013, 0.023, 0.024, 0.012], "leather")
disc(0.021, 0.014, (0.0, Y(0.335), 0.495), "metal"); disc(0.016, 0.018, (0.0, Y(0.335), 0.497), "red")
tube([(-0.035, Y(0.02), 0.475), (-0.035, Y(0.10), 0.505), (-0.035, Y(0.17), 0.525)], [0.012, 0.012, 0.014], "leather")
# pedals
for px, w, h in ((DX + 0.115, 0.052, 0.15), (DX + 0.02, 0.070, 0.075), (DX - 0.085, 0.060, 0.075)):
    lean = Matrix.Rotation(math.radians(-28), 4, "X")
    box((w, 0.012, h), (px, Y(0.72), 0.39), "metal", 0.004, lean)
    for q in range(3): box((w * .8, 0.006, 0.008), (px, Y(0.712 + (q - 1) * .012), 0.39 + (q - 1) * 0.024), "black", 0.002, lean)
    tube([(px, Y(0.735), 0.41), (px, Y(0.80), 0.58)], 0.009, "metal")
# doors: armrest, handle, speaker; belts; mirror; sun visors
for side in (-1, 1):
    w = beside(side, Y(0.12), 0.66)
    box((0.055, 0.42, 0.045), (side * (w - 0.015), Y(0.08), 0.66), "leather", 0.018)
    box((0.012, 0.44, 0.012), (side * (w - 0.006), Y(0.10), 0.705), "metal", 0.004)
    tube([(side * w, Y(0.20), 0.765), (side * (w - 0.030), Y(0.21), 0.768), (side * (w - 0.030), Y(0.31), 0.775), (side * w, Y(0.32), 0.775)], 0.009, "metal")
    w = beside(side, Y(0.33), 0.50)
    disc(0.075, 0.012, None, "black", m=Matrix.Translation((side * (w - 0.004), Y(0.33), 0.50)) @ Matrix.Rotation(math.pi / 2, 4, "Y"))
    for q in (-0.085, 0.085):
        tube([(side * 0.36 + q, Y(-0.295), 0.99), (side * 0.36 + q * 1.05, Y(-0.215), 0.93), (side * 0.36 + q * 1.1, Y(-0.165), 0.75), (side * 0.36 + q * 0.9, Y(-0.12), 0.57)], 0.024, "belt", flat=0.12)
tilt = Matrix.Rotation(math.radians(8), 4, "X") @ Matrix.Rotation(math.radians(-14), 4, "Z")
box((0.24, 0.022, 0.066), (0.0, Y(0.34), 1.215), "black", 0.010, tilt)
box((0.225, 0.004, 0.054), (-0.003, Y(0.327), 1.214), "mirror", 0.0, tilt)
tube([(0, Y(0.35), 1.22), (0, Y(0.385), 1.262)], 0.008, "black")
join("Interior", [lining, shell])
steering_wheel((DX, Y(0.405), 0.878), 13)
dial_screen((DX, Y(0.505), 0.946))

for o in old.values(): bpy.data.objects.remove(o)
for o in [o for o in bpy.data.objects if o.type == "EMPTY"]: bpy.data.objects.remove(o)

parts = finish(out)
print("HUBS", {k: v.round(3).tolist() for k, v in hubs.items()}, "BODY", np.array(parts["Body"].bound_box).min(0).round(3), np.array(parts["Body"].bound_box).max(0).round(3))
print("DONE")
