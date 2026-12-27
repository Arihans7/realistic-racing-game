"""Turns the downloaded six-wheeler into the game's 6x6: badges and lettering off, brought to the real car's size, six separate wheels, a cabin built from scratch.
blender -b --factory-startup --disable-autoexec -P tools/prepare_offroad.py -- <body.fbx> <wheels.fbx> assets/cars/offroad/offroad.glb [draft]"""
import math, os, sys
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from car_parts import box, dial_screen, disc, join, steering_wheel, tube
from car_build import finish, lighter, loose, make, plate_uv, read, sticker, tree_of

src, wheel_src, out = sys.argv[sys.argv.index("--") + 1:][:3]
SCALE = 0.866          # the download is 15.5 % larger than the real car
S = 0.061              # moves the model so that its origin lies under the physics car's centre of gravity
R = 0.472
AXLES = {"F": 2.1255, "M": -1.018, "R": -2.055}

bpy.ops.wm.read_factory_settings(use_empty=True)
for path in (src, wheel_src): bpy.ops.import_scene.fbx(filepath=path)
old = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
for o in list(bpy.data.objects):
    if o.type != "MESH": bpy.data.objects.remove(o)
for o in old.values(): o.name = "old " + o.name
for m in list(bpy.data.materials): m.name = "old " + m.name

# --- what every piece becomes, by object and material; places are those of the download (x right, y ahead, z up). None: badges and hidden bits.
WHEELS = ("FL", "FR", "RM", "RR", "RB", "RT")
GONE = ("Brabus Logo", "BLogo2", "RLogo")
NETS = ("FNet", "FBNet", "HNet")           # tens of thousands of triangles of wire: woven anew over the same surface
def net(v, step=0.021, wide=0.0065):
    q = v.reshape(-1, 3); lo, hi = q.min(0), q.max(0)
    xs = np.linspace(lo[0], hi[0], 25); at = np.clip(np.digitize(q[:, 0], xs) - 1, 0, 23); mid = (xs[1:] + xs[:-1]) / 2
    full = [i for i in range(24) if (at == i).any()]
    f = lambda pick: np.array([pick(q[at == i]) for i in full])
    depth, low, high = f(lambda p: np.median(p[:, 1])), f(lambda p: p[:, 2].min()), f(lambda p: p[:, 2].max())
    g = lambda table, x: np.interp(x, mid[full], table)
    tri, nor = [], []
    tall = hi[2] - lo[2]
    for s in (-1, 1):
        for x0 in np.arange(lo[0] - tall, hi[0] + tall, step * math.sqrt(2)):
            t = np.linspace(0, tall, max(2, int(tall / 0.03) + 1))
            x, z = x0 + s * t, lo[2] + t
            for i in range(len(t) - 1):
                a, b = np.array([x[i], z[i]]), np.array([x[i + 1], z[i + 1]])
                m = (a + b) / 2
                if not (lo[0] < min(a[0], b[0]) and max(a[0], b[0]) < hi[0] and g(low, m[0]) < m[1] < g(high, m[0])): continue
                w = np.array([-(b - a)[1], (b - a)[0]]); w *= wide / 2 / np.linalg.norm(w)
                c = [np.array([p[0], g(depth, p[0]) + s * 0.001, p[1]]) for p in (a - w, a + w, b + w, b - w)]
                slope = (g(depth, m[0] + 0.01) - g(depth, m[0] - 0.01)) / 0.02
                n = np.array([-slope, 1, 0]); n /= np.linalg.norm(n)
                for k in ((0, 1, 2), (0, 2, 3)):
                    f3 = [c[j] for j in k]
                    if np.cross(f3[1] - f3[0], f3[2] - f3[0]).dot(n) < 0: f3 = f3[::-1]
                    tri.append(f3); nor.append([n] * 3)
    return np.array(tri), np.array(nor)
def kind(obj, m, lo, hi, count):
    mid, size = (lo + hi) / 2, hi - lo
    share = min(1.0, 8.5 / math.sqrt(count) * (0.35 if size.max() < 0.08 else 1))
    if m == "Material": return "body", min(1.0, share * 1.7)
    if m == "Material.010": return "glass", 1
    if m == "Material.013": return "red", share
    if obj == "front shell":
        if m == "Material.002": return ("cover", share) if count > 2000 else ("head_light", share)
        if m in ("Material.004", "Material.022"): return ("head_light", share) if size.max() > 0.05 else None
        if m == "Material.003": return None if count > 11000 else ("lamp", share)
        if m == "Material.001": return ("metal", 0.05) if count > 20000 else ("lamp", share * 0.6)
        return ("gloss", share * 0.4) if count == 4352 else ("trim", share)
    if obj == "front fender.001":               # the light bar on the roof
        return {"Material.005": "weave", "Material.004": "head_light", "Material.002": "cover"}.get(m, "lamp"), share * (1 if m == "Material.005" else 0.7)
    if obj == "RLights": return {"Material.002": "cover", "Material.014": "red_cover", "Material.015": "red_cover", "Material.022": "brake_light", "Material.004": "brake_light", "Material.001": "lamp"}.get(m, "trim"), share
    if obj == "RBumper":
        if m == "Material.002": return "cover", share
        if m == "Material.014": return "red_cover", share
        if m == "Material.004": return "lamp", 0.02
        if m == "Material.003": return "metal", 0.022 if count > 100000 else 0.06
        return "gloss", 0.02 if count > 10000 else share
    if obj == "SMirrors":
        if m == "Material.001": return ("lamp" if mid[2] > 1.849 and size[2] < 0.1 else "mirror"), share
        return ("cover" if m == "Material.002" else "trim"), share
    if obj == "Roof":
        if m == "Material.008": return "cabin suede", 0.6
        if size.max() < 0.12 and 1.6 < mid[1] < 1.8: return None            # lettered badges on the front wings
        return "trim", share
    if obj in ("hood", "front custom fender") and m == "Material.005": return "weave", share * 2
    if m == "Material.005" or m in ("Material.034", "Material.006", "Material.007", "Material.008"):
        return "trim", share
    if obj == "FBPlate": return "metal", 0.09
    if obj == "BezierCurve": return "gloss", 0.18
    if m == "Material.001": return "metal" if obj in ("Silancers", "Suspension") else "gloss", share
    if m == "Material.003": return "trim" if obj == "back cab" and count == 3968 else "lamp", share * (1 if count < 5000 else 0.2)
    if m == "Material.012": return "metal", share
    raise SystemExit(f"no rule for {obj} {m}")

NODE = {"glass": "Glass", "cover": "Glass", "red_cover": "Glass", "head_light": "Lights_Head", "brake_light": "Lights_Brake"}
groups, seen = {}, {}
for name, o in old.items():
    if name[:2] in WHEELS and any(w in name for w in ("Tire", "Rim", "Disk", "Caliper")) or name in GONE: continue
    v, n, k, names = read(o, (0, 0, 0))
    for i, m in enumerate(names):
        if not (k == i).any(): continue
        a, b = v[k == i], n[k == i]
        piece = loose(a)
        for p in range(piece.max() + 1):
            s = piece == p
            q = a[s].reshape(-1, 3)
            if name in NETS:
                c, d = net(a[s])
                seen[name] = seen.get(name, 0) + len(c)
                groups.setdefault(("Body", "trim"), []).append((c * SCALE + (0, S, 0), d))
                continue
            use = kind(name, m, q.min(0), q.max(0), int(s.sum()))
            if use is None: continue
            c, d = lighter(a[s], b[s], use[1])
            seen[name] = seen.get(name, 0) + len(c)
            node = "Interior" if use[0].startswith("cabin ") else NODE.get(use[0], "Body")
            c = c * SCALE + (0, S, 0)
            groups.setdefault((node, use[0].removeprefix("cabin ")), []).append((c, d))
            if name == "Doors" and use[0] == "body":        # the window frames from inside, which the download lacks
                f = np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0]); f /= np.maximum(np.linalg.norm(f, axis=1, keepdims=True), 1e-9)
                up = (c[..., 2].min(1) > 1.50) & (f[:, 0] * np.sign(c[:, 0, 0]) > 0.02)
                groups.setdefault(("Interior", "suede"), []).append(((c[up] - (np.sign(c[0, 0, 0]) * 0.006, 0, 0))[:, ::-1], -d[up][:, ::-1]))
print("PIECES", dict(sorted(seen.items(), key=lambda x: -x[1])))
all_of = lambda node: [(np.concatenate([x[0] for x in g]), np.concatenate([x[1] for x in g]), None, k) for (where, k), g in groups.items() if where == node]

P = lambda x, y, z: (x, y + S, z)          # below: places on the car at its real size, y from the middle of the download
turn = lambda a, axis: Matrix.Rotation(math.radians(a), 4, axis)
body = make("shell", all_of("Body"))
tree = tree_of(np.concatenate([x[0] for x in groups["Body", "body"]]))
plate = sticker(tree, (0, -3.30, 0.795), (1, 0, 0), (0, 0, 1), (0.52, 0.106), "plate", (8, 2), 0.004)
stickers = make("stickers", [plate]) if len(plate[0]) else None
join("Body", [o for o in (body, stickers) if o])
for name in ("Glass", "Lights_Head", "Lights_Brake"): make(name, all_of(name))

# --- wheels: one of each kind is prepared, the others are copies, mirrored on the right
def whole(name):
    v, n, k, names = read(old[name], (0, 0, 0), SCALE)
    return v, n, k, names
tv, tn, _, _ = whole("FLTire")
lo, hi = tv.reshape(-1, 3).min(0), tv.reshape(-1, 3).max(0)
middle = (lo + hi) / 2
half = (hi[0] - lo[0]) / 2
size = R / ((hi[2] - lo[2]) / 2)
HUB_X = -middle[0]
print("TYRE radius %.3f, half width %.3f, hub at %.3f, brought to size by %.3f" % ((hi[2] - lo[2]) / 2, half, HUB_X, size))
def own(v): return (v - middle) * (1, size, size)
def pieces(v, n, share):
    piece = loose(v); got = [lighter(v[piece == p], n[piece == p], share) for p in range(piece.max() + 1)]
    return np.concatenate([g[0] for g in got]), np.concatenate([g[1] for g in got])
def round_uv(v):
    """The way round the tyre from left to right, the way across it from bead to bead, like the turned tyres of the other cars."""
    a = np.arctan2(v[..., 2], v[..., 1]); a = a[:, :1] + (a - a[:, :1] + math.pi) % math.tau - math.pi
    r = np.hypot(v[..., 1], v[..., 2]); o = np.clip(-v[..., 0] / half, -1, 1)
    wall = np.clip((r - 0.26) / (0.425 - 0.26), 0, 1) * 0.31
    return np.stack([a / math.tau * 8, np.where(r > 0.425, 0.5 + o * 0.19, np.where(o > 0, 1 - wall, wall))], -1)
v, n = pieces(own(tv), tn, 0.062)
wheel = [(v, n, round_uv(v), "tyre")]
v, n, k, names = whole("FLRim")
for i, m in enumerate(names):
    if not (k == i).any() or m[-3:] in ("019", "020", "021", "023"): continue           # caps with the maker's sign, valve
    a, b = own(v[k == i]), n[k == i]
    piece = loose(a)
    for p in range(piece.max() + 1):
        s = piece == p
        c, d = lighter(a[s], b[s], 0.30 if s.sum() > 900 else 0.10)
        wheel.append((c, d, None, "gloss" if m.endswith("024") else "metal" if s.sum() < 900 else "rim"))
v, n, k, names = whole("FLBDisk")
for i, m in enumerate(names): wheel.append((own(v[k == i]) * (1, 1.12, 1.12), n[k == i], None, "disc" if m.endswith("009") else "metal"))
face = min(x[0][..., 0].min() for x in wheel if x[3] == "rim")
# the download's calipers have 335,000 triangles each and do not get lighter: a plain one in its place, ahead of the axle
def caliper():
    bm = bmesh.new(); rings = []
    for a in np.linspace(-38, 38, 9):
        c, q = math.cos(math.radians(a)), math.sin(math.radians(a)); slim = 0.012 if abs(a) > 37 else 0.0
        rings.append([bm.verts.new((x, r * c, r * q)) for x, r in ((-0.062 + slim, 0.120), (-0.062 + slim, 0.196 - slim), (-0.040, 0.212 - slim), (0.040, 0.212 - slim), (0.058 - slim, 0.196 - slim), (0.058 - slim, 0.120))])
    for a, b in zip(rings, rings[1:]):
        for i in range(6): bm.faces.new((a[i], a[(i + 1) % 6], b[(i + 1) % 6], b[i]))
    bm.faces.new(rings[0]); bm.faces.new(rings[-1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges if e.calc_face_angle(0) > 0.5], offset=0.004, segments=2, affect="EDGES")
    bmesh.ops.triangulate(bm, faces=bm.faces)
    v = np.array([[p.co[:] for p in f.verts] for f in bm.faces]); n = np.array([[f.normal[:]] * 3 for f in bm.faces]); bm.free()
    return v, n
v, n = caliper()
def side_of(items, s):
    if s < 0: return items
    return [(a[:, ::-1] * (-1, 1, 1), b[:, ::-1] * (-1, 1, 1), None if t is None else t[:, ::-1] * (1, 1), m) for a, b, t, m in items]
for code in ("FL", "FR", "ML", "MR", "RL", "RR"):
    s = -1 if code[1] == "L" else 1
    hub = np.array([s * HUB_X, AXLES[code[0]], R])
    o = make("part " + code, [(a + hub, b, t, m) for a, b, t, m in side_of(wheel, s)], hub)
    disc(0.056, 0.014, (hub[0] + s * (-face + 0.002), hub[1], hub[2]), "gloss", "X", 32); disc(0.040, 0.020, (hub[0] + s * (-face + 0.002), hub[1], hub[2]), "metal", "X", 32)
    cap = join("cap"); cap.data.transform(Matrix.Translation(-Vector(hub))); cap.location = hub
    bpy.ops.object.select_all(action="DESELECT")
    cap.select_set(True); o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.join()
    o.name = o.data.name = "Wheel_" + code
    make("Caliper_" + code, [(a + hub, b, None, m) for a, b, _, m in side_of([(v, n, None, "red")], s)], hub)

# --- cabin, all of it new: the download is empty inside
shell = make("cabin", all_of("Interior"))
B = lambda size, at, m, bevel=0.006, rot=None: box(size, P(*at), m, bevel, rot)
T = lambda pts, r, m, **k: tube([P(*p) for p in pts], r, m, **k)
D = lambda r, h, at, m, axis="Z": disc(r, h, P(*at), m, axis, 28)
B((1.47, 2.30, 0.03), (0, 0.24, 0.665), "carpet"); B((1.47, 0.03, 0.86), (0, 1.375, 1.09), "carpet"); B((1.47, 0.03, 1.09), (0, -0.90, 1.225), "carpet")
# console with selector, transfer case lever, cup holders
B((0.27, 1.62, 0.34), (0, 0.42, 0.84), "leather", 0.03); B((0.215, 0.74, 0.012), (0, 0.66, 1.012), "carbon")
B((0.25, 0.42, 0.07), (0, 0.06, 1.045), "seat", 0.025)
T([(0.0, 0.80, 1.00), (0.0, 0.79, 1.08), (0.0, 0.775, 1.13)], [0.012, 0.012, 0.012], "metal"); T([(0.0, 0.785, 1.10), (0.0, 0.775, 1.135), (0.0, 0.762, 1.175), (0.0, 0.758, 1.185)], [0.014, 0.025, 0.023, 0.010], "leather")
for x in (-0.055, 0.055): D(0.040, 0.016, (x, 0.42, 1.016), "metal"); D(0.034, 0.020, (x, 0.42, 1.016), "black")
B((0.05, 0.03, 0.02), (-0.06, 0.66, 1.022), "metal", 0.004); B((0.05, 0.03, 0.02), (0.06, 0.66, 1.022), "metal", 0.004)
# dashboard: upright, with grab handle, three lock switches in the middle, round vents
B((1.47, 0.40, 0.30), (0, 1.175, 1.375), "leather", 0.03); B((1.47, 0.40, 0.05), (0, 1.185, 1.525), "leather", 0.022); B((1.47, 0.22, 0.42), (0, 1.27, 1.05), "black", 0.02)
B((1.42, 0.014, 0.088), (0, 0.971, 1.400), "carbon", 0.004); B((1.44, 0.016, 0.008), (0, 0.970, 1.350), "metal", 0.003); B((1.44, 0.016, 0.008), (0, 0.970, 1.449), "metal", 0.003)
B((0.30, 0.12, 0.34), (0, 1.03, 1.19), "leather", 0.02); B((0.26, 0.014, 0.15), (0, 0.966, 1.24), "black", 0.004)
for i, x in enumerate((-0.052, 0.0, 0.052)): B((0.044, 0.012, 0.026), (x, 0.963, 1.400), "metal", 0.004); B((0.012, 0.006, 0.006), (x, 0.955, 1.404), "red", 0.001)
for i in range(3): D(0.021, 0.022, (-0.075 + i * 0.075, 0.952, 1.265), "metal", "Y")
for i in range(6): B((0.030, 0.010, 0.018), (-0.0925 + i * 0.037, 0.957, 1.205), "gloss", 0.003)
for x in (-0.655, -0.150, 0.150, 0.655):
    D(0.047, 0.030, (x, 0.962, 1.478 if abs(x) < 0.3 else 1.470), "metal", "Y"); D(0.039, 0.034, (x, 0.962, 1.478 if abs(x) < 0.3 else 1.470), "black", "Y")
    for a in (0, 60, 120): box((0.074, 0.006, 0.005), P(x, 0.943, 1.478 if abs(x) < 0.3 else 1.470), "metal", 0.001, turn(a, "Y"))
T([(0.24, 0.965, 1.47), (0.25, 0.925, 1.475), (0.30, 0.912, 1.478), (0.50, 0.912, 1.478), (0.55, 0.925, 1.475), (0.56, 0.965, 1.47)], 0.015, "leather")
B((0.300, 0.018, 0.140), (0, 1.03, 1.625), "black", 0.006); B((0.278, 0.006, 0.118), (0, 1.0195, 1.625), "screen_off", 0.001)
B((0.35, 0.20, 0.018), (-0.37, 1.125, 1.672), "leather", 0.008)
for x in (-0.54, -0.20): B((0.018, 0.18, 0.130), (x, 1.135, 1.612), "leather", 0.007)
B((0.34, 0.02, 0.120), (-0.37, 1.160, 1.608), "black")
# doors, pillars, belts
for s in (-1, 1):
    for y, long in ((0.895, 0.965), (-0.085, 0.82)):
        B((0.030, long, 0.79), (s * 0.732, y, 1.145), "leather", 0.010); B((0.012, long * 0.72, 0.20), (s * 0.715, y, 1.40), "seat", 0.005)
        B((0.075, long * 0.50, 0.045), (s * 0.695, y - 0.02, 1.245), "leather", 0.016); B((0.010, long * 0.78, 0.022), (s * 0.714, y, 1.505), "carbon", 0.003)
        T([(s * 0.712, y + long * 0.30, 1.44), (s * 0.690, y + long * 0.29, 1.44), (s * 0.690, y + long * 0.20, 1.44), (s * 0.712, y + long * 0.19, 1.44)], 0.008, "metal")
        D(0.075, 0.018, (s * 0.712, y + long * 0.27, 0.93), "metal", "X"); D(0.068, 0.024, (s * 0.712, y + long * 0.27, 0.93), "black", "X")
        B((0.05, long * 0.55, 0.10), (s * 0.700, y - 0.08, 0.86), "leather", 0.012)
    B((0.045, 0.090, 1.42), (s * 0.722, 0.368, 1.42), "suede", 0.012); B((0.030, 0.42, 0.90), (s * 0.732, -0.70, 1.10), "leather", 0.010); B((0.030, 0.06, 0.86), (s * 0.732, 1.40, 1.10), "leather", 0.010)
    for y, top in ((0.40, 1.93), (-0.50, 1.85)): T([(s * 0.690, y - 0.05, top), (s * 0.688, y - 0.06, 1.45), (s * 0.690, y - 0.05, 0.90)], 0.024, "belt", flat=0.10)
    B((0.09, 0.12, 0.06), (s * 0.70, 1.110, 2.115), "suede", 0.015)                                       # upper corners of the windscreen
    B((0.056, 0.020, 0.056), (s * 0.704, 1.112, 2.060), "suede", 0.008)
    T([(s * 0.728, 1.035, 2.085), (s * 0.732, 1.145, 1.815), (s * 0.734, 1.262, 1.530)], 0.019, "suede")          # pillar between windscreen and door
    B((0.36, 0.13, 0.016), (s * 0.36, 1.035, 2.085), "suede", 0.006, turn(-24, "X"))                      # sun visors
    T([(s * 0.60, 0.80, 2.12), (s * 0.60, 0.78, 2.07), (s * 0.60, 0.62, 2.07), (s * 0.60, 0.60, 2.12)], 0.011, "leather")
B((0.24, 0.030, 0.075), (0, 1.050, 2.000), "black", 0.012); B((0.222, 0.004, 0.060), (0, 1.0335, 2.000), "mirror", 0.001); T([(0, 1.06, 2.02), (0, 1.10, 2.10)], 0.010, "black")
B((0.20, 0.16, 0.030), (0, 0.93, 2.150), "black", 0.010)
B((1.02, 0.60, 0.012), (0, 0.572, 2.176), "suede", 0.004); B((0.12, 0.018, 0.012), (0, 0.80, 2.166), "black", 0.004)          # closed blind of the sunroof
# seats
def seat(x, y, wide=0.50):
    lean = turn(13, "X")
    B((wide - 0.10, 0.42, 0.24), (x, y, 0.80), "black", 0.02)
    B((wide - 0.13, 0.50, 0.13), (x, y + 0.01, 1.015), "seat", 0.045, turn(5, "X"))
    B((wide - 0.13, 0.11, 0.60), (x, y - 0.285, 1.345), "seat", 0.045, lean)
    for s in (-1, 1):
        B((0.095, 0.51, 0.16), (x + s * (wide / 2 - 0.045), y, 1.030), "leather", 0.042, turn(5, "X"))
        B((0.095, 0.16, 0.56), (x + s * (wide / 2 - 0.045), y - 0.270, 1.330), "leather", 0.042, lean)
        T([(x + s * 0.055, y - 0.355, 1.60), (x + s * 0.055, y - 0.375, 1.74)], 0.007, "metal")
    B((0.27, 0.10, 0.17), (x, y - 0.385, 1.775), "leather", 0.040, lean); B((wide - 0.06, 0.05, 0.62), (x, y - 0.345, 1.335), "black", 0.020, lean)
for x in (-0.37, 0.37): seat(x, 0.47); seat(x, -0.42, 0.54)
B((0.20, 0.44, 0.13), (0, -0.42, 1.015), "seat", 0.04, turn(5, "X")); B((0.20, 0.10, 0.56), (0, -0.70, 1.33), "seat", 0.04, turn(13, "X"))
for i, x in enumerate((-0.44, -0.30)): B((0.075 if i == 0 else 0.05, 0.012, 0.09 if i == 0 else 0.13), (x, 1.245, 0.84), "metal", 0.004, turn(-25, "X")); T([(x, 1.25, 0.88), (x, 1.31, 1.05)], 0.008, "black")
T([(-0.40, 0.95, 1.435), (-0.55, 0.915, 1.450)], [0.006, 0.010], "black"); T([(-0.34, 0.95, 1.435), (-0.19, 0.915, 1.450)], [0.006, 0.010], "black")
B((0.12, 0.26, 0.11), (-0.37, 1.02, 1.420), "leather", 0.03)
join("Interior", [shell])
steering_wheel(P(-0.37, 0.850, 1.430), 24, "leather")
dial_screen(P(-0.37, 1.140, 1.608), 12, (0.140, 0.038))

for o in old.values(): bpy.data.objects.remove(o)
parts = finish(out)
count = sum(len(p.vertices) - 2 for o in parts.values() for p in o.data.polygons)
print("HUBS", HUB_X.round(3), "BODY", np.array(parts["Body"].bound_box).min(0).round(3), np.array(parts["Body"].bound_box).max(0).round(3), "TRIANGLES", count)
print("DONE")
