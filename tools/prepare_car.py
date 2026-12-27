"""Turns the downloaded supercar into the game's model: right size, separate parts, no badges, a finished cockpit.
blender -b --factory-startup -P tools/prepare_car.py -- <model.glb> assets/cars/supercar/supercar.glb"""
import math, os, sys
import bpy, bmesh
import numpy as np
from mathutils import Matrix, Vector
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from car_parts import add, box, dial_screen, disc, join, mat, steering_wheel, tube

src, out = sys.argv[sys.argv.index("--") + 1:]
LENGTH = 4.6
AXLES_MIDDLE = 0.1855      # the physics car's wheelbase centre lies this far ahead of its centre of gravity
SHEET = 1932.0             # the texture rectangles below were read off a picture this big

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
old = {o.name: o for o in bpy.data.objects if o.type == "MESH"}

def world(o):
    c = np.empty(len(o.data.vertices) * 3)
    o.data.vertices.foreach_get("co", c)
    m = np.array(o.matrix_world)
    return c.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3]

b = world(old["car_body_car_body_0"])
scale = LENGTH / np.ptp(b[:, 1])
tyres = {k: world(old[f"car_wheel_{k}_car_tire_0"]) for k in ("FL", "FR", "BL", "BR")}
ground = np.mean([v[:, 2].min() for v in tyres.values()])
mid = lambda v: (v.min(0) + v.max(0)) / 2
axles = np.mean([mid(v)[1] for v in tyres.values()])
origin = np.array([(b[:, 0].min() + b[:, 0].max()) / 2, axles - AXLES_MIDDLE / scale, ground])   # on the road, under the centre of gravity
to_car = lambda v: (v - origin) * scale
hub = {k: Vector(to_car(mid(v))) for k, v in tyres.items()}

class Source:
    """One mesh of the download: triangles, UVs and smooth normals in car coordinates, and which loose piece each belongs to."""
    def __init__(self, name):
        o = old[name]
        me = o.data
        self.v = to_car(world(o))
        lv = np.empty(len(me.loops), int)
        me.loops.foreach_get("vertex_index", lv)
        self.tri = lv.reshape(-1, 3)
        uv = np.empty(len(me.loops) * 2)
        me.uv_layers[0].data.foreach_get("uv", uv)
        self.uv = uv.reshape(-1, 3, 2)
        nor = np.array([tuple(c.vector) for c in me.corner_normals])
        r = np.array(o.matrix_world)[:3, :3]
        nor = nor @ np.linalg.inv(r)
        self.nor = (nor / np.linalg.norm(nor, axis=1, keepdims=True)).reshape(-1, 3, 3)
        c = self.uv.mean(1)
        self.sheet = np.stack([c[:, 0], 1 - c[:, 1]], 1) * SHEET
        self.at = self.v[self.tri].mean(1)
        _, ids = np.unique(np.round(self.v, 4), axis=0, return_inverse=True)
        t = ids.ravel()[self.tri]
        par = np.arange(t.max() + 1)
        while True:
            new = par.copy()
            for q in range(3): np.minimum.at(new, t[:, q], par[t].min(1))
            new = new[new]
            if (new == par).all(): break
            par = new
        self.piece = par[t[:, 0]]

    def rect(self, x0, y0, x1, y1):
        s = self.sheet
        return (s[:, 0] > x0) & (s[:, 0] < x1) & (s[:, 1] > y0) & (s[:, 1] < y1)

    def pieces(self, test):
        """All triangles of loose pieces for which test(triangle mask) holds."""
        m = np.zeros(len(self.tri), bool)
        for l in np.unique(self.piece):
            s = self.piece == l
            if test(s): m |= s
        return m

def make(name, groups, at=Vector((0, 0, 0))):
    """groups: list of (source, mask, material name). Vertices are placed relative to `at`."""
    co, uvs, nors, idx = [], [], [], []
    me = bpy.data.meshes.new(name)
    for k, (s, m, material) in enumerate(groups):
        me.materials.append(mat(material))
        co.append(s.v[s.tri[m]].reshape(-1, 3) - np.array(at))
        uvs.append(s.uv[m].reshape(-1, 2))
        nors.append(s.nor[m].reshape(-1, 3))
        idx += [k] * int(m.sum())
    co, uvs, nors = np.concatenate(co), np.concatenate(uvs), np.concatenate(nors)
    # weld corners that share place, UV and normal, so the engine can build detail levels
    key = np.round(np.hstack([co * 1e4, uvs * 1e5, nors * 100])).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    faces = inv.reshape(-1, 3)
    good = (faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])
    me.from_pydata(co[first].tolist(), [], faces[good].tolist())
    me.polygons.foreach_set("material_index", np.array(idx)[good])
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", uvs[first][faces[good]].ravel())
    me.normals_split_custom_set_from_vertices(nors[first].tolist())
    o = bpy.data.objects.new(name, me)
    o.location = at
    bpy.context.scene.collection.objects.link(o)
    print("PART", name.ljust(14), len(me.polygons), "triangles")
    return o

body = Source("car_body_car_body_0")
badge = body.pieces(lambda s: body.rect(350, 950, 398, 1012)[s].all())
cabin = body.pieces(lambda s: abs(body.at[s][:, 0]).max() < 0.80 and body.at[s][:, 2].min() > 0.2 and (body.sheet[s][:, 0].min() > 1000) and body.at[s][:, 1].min() > -0.45 and body.at[s][:, 1].max() < 1.4 and s.sum() > 100)
brake = body.rect(1163, 1163, 1583, 1252)
head = body.rect(1375, 1262, 1600, 1395) | body.rect(1345, 1350, 1382, 1416) | body.rect(1385, 1370, 1410, 1417)
print("BADGES", badge.sum(), "CABIN", cabin.sum(), "BRAKE", brake.sum(), "HEAD", head.sum())
make("Body", [(body, ~(badge | cabin | brake | head), "body")])
make("Lights_Brake", [(body, brake, "brake_light")])
make("Lights_Head", [(body, head, "head_light")])
glass = Source("car_glass_car_glass_0")
make("Glass", [(glass, np.ones(len(glass.tri), bool), "glass")])

for old_name, name in (("FL", "FL"), ("FR", "FR"), ("BL", "RL"), ("BR", "RR")):
    rim, tyre, cal = Source(f"car_wheel_{old_name}_car_body_0"), Source(f"car_wheel_{old_name}_car_tire_0"), Source(f"car_brake_{old_name}_car_body_0")
    rotor = rim.pieces(lambda s: rim.sheet[s][:, 0].min() > 1600)
    make("Wheel_" + name, [(rim, ~rotor, "body"), (tyre, np.ones(len(tyre.tri), bool), "tyre"), (rim, rotor, "disc")], hub[old_name])
    make("Caliper_" + name, [(cal, np.ones(len(cal.tri), bool), "body")], hub[old_name])

# --- cabin: the download's plain shell gets real materials by place, everything the driver looks at is built here
n = body.nor[:, 0] * 0
face_n = np.cross(body.v[body.tri[:, 1]] - body.v[body.tri[:, 0]], body.v[body.tri[:, 2]] - body.v[body.tri[:, 0]])
face_n /= np.linalg.norm(face_n, axis=1, keepdims=True) + 1e-12
x, y, z = body.at.T
seat = cabin & body.rect(1600, 500, 1932, 1560) & body.pieces(lambda s: s.sum() == 239)
door = cabin & body.pieces(lambda s: s.sum() == 165)
tub = cabin & ~seat & ~door
floor = tub & (z < 0.30) & (face_n[:, 2] > 0.7)
roof = tub & (z > 0.92)
console = tub & ~floor & (abs(x) < 0.16) & (z < 0.80) & (y > -0.05) & (y < 0.98)
dash = tub & ~(floor | roof | console)
print("SEATS", seat.sum(), "DOORS", door.sum(), "FLOOR", floor.sum(), "ROOF", roof.sum(), "CONSOLE", console.sum(), "REST", dash.sum())
shell = make("Interior", [(body, seat, "seat"), (body, door | dash, "leather"), (body, floor, "carpet"), (body, roof, "suede"), (body, console, "carbon")])

S = 0.2845                      # the download's own middle to the car's origin, forward
DX = -0.36                      # driver's side
def Y(v): return v + S

# instrument hood: a curved lid over the screen, standing on the dashboard
hood = []
for i in range(17):
    a = math.pi * i / 16
    hood.append((DX + math.cos(a) * 0.175, math.sin(a) ** 0.55 * 0.088))
bm = bmesh.new()
rows = []
for yy, grow, lift in ((0.535, 1.0, 0.0), (0.545, 1.04, 0.004), (0.66, 1.02, 0.0), (0.78, 0.92, -0.035)):
    rows.append([bm.verts.new((DX + (hx - DX) * grow, Y(yy), 0.728 + hz * grow + lift)) for hx, hz in hood])
for r0, r1 in zip(rows, rows[1:]):
    for q in range(16): bm.faces.new((r0[q], r0[q + 1], r1[q + 1], r1[q]))
inner = [bm.verts.new((DX + (hx - DX) * 0.95, Y(0.54), 0.728 + hz * 0.93)) for hx, hz in hood]
deep = [bm.verts.new((DX + (hx - DX) * 0.90, Y(0.63), 0.728 + hz * 0.90)) for hx, hz in hood]
for r0, r1 in ((inner, rows[0]), (deep, inner)):
    for q in range(16): bm.faces.new((r0[q], r0[q + 1], r1[q + 1], r1[q]))
bm.faces.new(deep)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
add(bm, "suede")
box((0.36, 0.20, 0.03), (DX, Y(0.66), 0.722), "leather", 0.012)
# air vents, a strip across the dashboard, middle screen, buttons
for vx in (-0.62, -0.10, 0.10, 0.62):
    disc(0.040, 0.03, None, "metal", m=Matrix.Translation((vx, Y(0.625), 0.690)) @ Matrix.Rotation(math.radians(78), 4, "X"))
    disc(0.033, 0.034, None, "black", m=Matrix.Translation((vx, Y(0.6235), 0.690)) @ Matrix.Rotation(math.radians(78), 4, "X"))
    for q in (-0.016, 0.0, 0.016): box((0.060, 0.006, 0.004), (vx, Y(0.606), 0.690 + q), "metal", 0.001)
box((0.40, 0.012, 0.055), (0.38, Y(0.622), 0.690 - 0.055), "carbon", 0.004, Matrix.Rotation(math.radians(-12), 4, "X"))
box((0.21, 0.014, 0.125), (0.0, Y(0.545), 0.585), "black", 0.006, Matrix.Rotation(math.radians(-24), 4, "X"))
for q in range(5): disc(0.011, 0.012, None, "metal", m=Matrix.Translation((-0.066 + q * 0.033, Y(0.475), 0.492)) @ Matrix.Rotation(math.radians(50), 4, "X"))
# red start button and gear buttons on the console
disc(0.026, 0.012, (0.0, Y(0.33), 0.462), "metal"); disc(0.020, 0.016, (0.0, Y(0.33), 0.464), "red")
for q in range(3): box((0.05, 0.030, 0.012), (0.0, Y(0.25 - q * 0.042), 0.458), "black", 0.004)
# pedals and foot rest
for px, w, h in ((DX + 0.10, 0.055, 0.15), (DX - 0.01, 0.085, 0.075)):
    box((w, 0.012, h), (px, Y(0.80), 0.375), "metal", 0.004, Matrix.Rotation(math.radians(-28), 4, "X"))
    for q in range(3): box((w * .8, 0.006, 0.008), (px, Y(0.792 + (q - 1) * .012), 0.375 + (q - 1) * 0.024), "black", 0.002, Matrix.Rotation(math.radians(-28), 4, "X"))
    tube([(px, Y(0.82), 0.40), (px, Y(0.88), 0.56)], 0.009, "metal")
# end of the footwell, which the download leaves open
box((1.36, 0.02, 0.62), (0, Y(0.97), 0.47), "carpet", 0.0)
box((1.36, 0.60, 0.02), (0, Y(0.69), 0.215), "carpet", 0.0)
# door handles, belts, mirror
for side in (-1, 1):
    tube([(side * 0.665, Y(0.12), 0.62), (side * 0.635, Y(0.14), 0.625), (side * 0.635, Y(0.30), 0.645), (side * 0.665, Y(0.32), 0.65)], 0.010, "metal")
    for q in (-0.085, 0.085):
        tube([(side * 0.36 + q, Y(-0.265), 0.80), (side * 0.36 + q * 1.05, Y(-0.215), 0.74), (side * 0.36 + q * 1.1, Y(-0.165), 0.60), (side * 0.36 + q * 0.9, Y(-0.12), 0.45)], 0.024, "belt", flat=0.12)
box((0.23, 0.022, 0.062), (0.0, Y(0.50), 0.985), "black", 0.010, Matrix.Rotation(math.radians(8), 4, "X") @ Matrix.Rotation(math.radians(-14), 4, "Z"))
box((0.215, 0.004, 0.050), (-0.003, Y(0.487), 0.984), "mirror", 0.0, Matrix.Rotation(math.radians(8), 4, "X") @ Matrix.Rotation(math.radians(-14), 4, "Z"))
tube([(0, Y(0.51), 0.99), (0, Y(0.56), 1.02)], 0.008, "black")
join("Interior", [shell])

steering_wheel((DX, Y(0.415), 0.618), 20)

dial_screen((DX, Y(0.585), 0.778))

for o in old.values(): bpy.data.objects.remove(o)
for o in [o for o in bpy.data.objects if o.type == "EMPTY"]: bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_image_format="NONE", export_yup=True, export_apply=False, export_animations=False)
print("DONE")
