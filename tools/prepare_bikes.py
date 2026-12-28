"""Prepares the two motorbikes: separates what moves, scales to the real wheelbase, exports for the game.

usage: blender -b --factory-startup -P prepare_bikes.py -- s1000rr|ninja model.glb out_folder [script for pictures]

Nodes: Body, Fork (turns with the bars), ForkLow (also moves with the front wheel), Swing (follows the rear wheel),
Wheel_F, Wheel_R, Glass, Dials (a flat screen with its own picture); empties Grip_L/R, Peg_L/R, Seat, Pivot, Axis.
In the game x is right, y up and the bike looks along -z; the origin lies on the road under the centre of gravity.
"""
import sys, os, math
import bpy, bmesh
from mathutils import Vector, Matrix
ARGS = sys.argv[sys.argv.index("--") + 1:]
KIND, SOURCE, OUT = ARGS[:3]
SHOW = ARGS[3] if len(ARGS) > 3 else ""
WHEELBASE = {"s1000rr": 1.441, "ninja": 1.455}[KIND]
FRONT = 0.51            # share of the weight on the front wheel, as in car_spec.gd

def clean(n): return n.encode("ascii", "ignore").decode()

def pieces():
    """Every mesh in the model's own pose, in the world's space: (name, bmesh, bone names)."""
    dg = bpy.context.evaluated_depsgraph_get()
    for o in [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Icosphere")]:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        me.transform(o.matrix_world)
        if o.matrix_world.determinant() < 0: me.flip_normals()
        yield clean(o.name), me, [g.name for g in o.vertex_groups]

def islands(me):
    """Face lists of the loose parts; seams in the shading count as joined."""
    key = {}; parent = list(range(len(me.vertices)))
    def root(i):
        while parent[i] != i: parent[i] = parent[parent[i]]; i = parent[i]
        return i
    for v in me.vertices:
        k = tuple(round(c, 5) for c in v.co)
        if k in key: parent[root(v.index)] = root(key[k])
        else: key[k] = v.index
    for p in me.polygons:
        a = root(p.vertices[0])
        for v in p.vertices[1:]: parent[root(v)] = a
    out = {}
    for p in me.polygons: out.setdefault(root(p.vertices[0]), []).append(p.index)
    return list(out.values())

def bounds(me, faces):
    c = [me.vertices[v].co for f in faces for v in me.polygons[f].vertices]
    return Vector([min(p[i] for p in c) for i in range(3)]), Vector([max(p[i] for p in c) for i in range(3)])

BONES = {"forks_u": "Fork", "handlebars": "Fork", "hbgrip_l": "Fork", "hbgrip_r": "Fork", "forks_l": "ForkLow", "misc_c": "ForkLow", "wheel_lf": "Wheel_F",
         "bikedisc_f": "Wheel_F", "swingarm": "Swing", "misc_a": "Swing", "extra_1": "Swing", "wheel_lr": "Wheel_R", "bikedisc_r": "Wheel_R"}

def group_bmw(name, me, bones):
    n = int(name.split("_")[1]) if name.startswith("Object_") else -1
    if n in (111, 113): return {"Wheel_F": range(len(me.polygons))}
    if n in (115, 117): return {"Wheel_R": range(len(me.polygons))}
    if n in (15, 22, 47): return {}          # stand-ins of the game the model was made for; its painted-on needles
    if n == 43: return {"Screen": range(len(me.polygons))}
    main = [max(v.groups, key=lambda g: g.weight).group if v.groups else -1 for v in me.vertices]
    out = {}
    for p in me.polygons:
        b = main[p.vertices[0]]; out.setdefault(BONES.get(bones[b].rsplit("_", 1)[0] if b >= 0 else "", "Body"), []).append(p.index)
    if n in (95,): out = {"Glass": range(len(me.polygons))}
    return out

def group_ninja(name, me, bones):
    n = name.split("Mesh_")[1][:4]
    if n in ("0153", "0162"): return {}       # stray bits
    if n in ("0009", "0006"): return {"Wheel_F": range(len(me.polygons))}
    if n in ("0010", "0007"): return {"Wheel_R": range(len(me.polygons))}
    if n == "0014": return {"Wheel_F": range(len(me.polygons))}
    if n == "0039": return {"Screen": range(len(me.polygons))}
    out = {}
    for isl in islands(me):
        lo, hi = bounds(me, isl); mid = (lo + hi) / 2; size = hi - lo; side = max(abs(lo.x), abs(hi.x))
        axis_y = AXLE_F.y - (mid.z - AXLE_F.z) * math.tan(RAKE) - 0.02
        off = abs(mid.y - axis_y) * math.cos(RAKE)
        g = "Body"
        if n == "0166": g = "Fork" if mid.y < 0.52 * 1.0 and side < 0.5 and mid.y > 0.12 and not (abs(mid.x) < 0.14 and mid.z > 1.03) else "Body"
        elif n == "0123" and hi.z > 1.08: g = "Glass|glass"
        elif n == "0123" and mid.y > 0.6: g = "Body|lamp"
        elif n == "0123": g = "Body|lamp"
        elif n == "0012" and mid.y < -0.6: g = "Body|tail"
        elif n == "0012" and mid.y > 0.6: g = "Body|head"
        elif mid.y > 0.74 and mid.z > 0.62 or (mid.z > 0.98 and size.length < 0.06 and mid.y > 0.5): g = "Body"
        elif mid.y > 0.4 and side < 0.17 and mid.z < 0.80 and off < 0.11 and max(size.y, size.z) < 0.62: g = "ForkLow" if mid.z < 0.52 else "Fork"
        elif mid.y > 0.5 and side < 0.17 and mid.z < 0.78 and lo.z > 0.12: g = "ForkLow"      # mudguard, callipers
        elif mid.y < -0.50 and hi.z < 0.62 and side < 0.22 and (mid - Vector((mid.x, AXLE_R.y, AXLE_R.z))).length < 0.45: g = "Swing"
        elif mid.y < -0.05 and mid.y > -0.95 and hi.z < 0.66 and lo.z > 0.17 and side < 0.22 and size.y > 0.42 and n in ("0018", "0000", "0001", "0002", "0170", "0004", "0178"): g = "Swing"
        out.setdefault(g, []).extend(isl)
    return out

# colour, metal, roughness; the Ninja's model has plain colours, here with the surfaces the real one has
LOOKS = {"001": ((.040, .041, .044), .88, .17), "002": ((.52, .45, .34), .95, .30), "003": ((.018, .018, .019), .6, .42), "": ((.36, .35, .34), .95, .27), "004": ((.012, .012, .013), .3, .28),
         "006": ((.03, .36, .035), .25, .32), "007": ((.42, .42, .43), .9, .33), "008": ((.75, .28, .01), 0, .2), "009": ((.42, .42, .43), 1, .30), "010": ((.018, .018, .019), 0, .60),
         "011": ((.028, .028, .030), .55, .42), "012": ((.020, .020, .021), 0, .62), "013": ((.05, .05, .052), .8, .45), "016": ((.016, .016, .017), .1, .45), "017": ((.014, .014, .015), 0, .55),
         "018": ((.27, .27, .28), .85, .38), "019": ((.55, .02, .02), 0, .35), "020": ((.40, .40, .41), 1, .33)}
BMW = {59: "cover", 63: "cover", 95: "glass", 79: "mirror", 103: "red_cover", 107: "red_cover", 105: "tail", 109: "tail", 61: "head", 65: "head", 91: "head", 113: "tyre", 117: "tyre"}

def plain(name, look=((.02, .02, .02), 0, .5)):
    m = bpy.data.materials.get(name)
    if m: return m
    m = bpy.data.materials.new(name); m.use_nodes = True; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*look[0], 1); b.inputs["Metallic"].default_value = look[1]; b.inputs["Roughness"].default_value = look[2]
    return m

def dress(name, me, kind):
    """Names the surfaces that the game treats specially; gives the Ninja its real ones."""
    if KIND == "s1000rr": kind = kind or BMW.get(int(name.split("_")[1]), "")
    for i, m in enumerate(me.materials):
        n = clean(m.name).split("Vt_Liu")[-1].strip(".")
        if kind: me.materials[i] = plain(kind) if KIND == "ninja" or kind != "tyre" else m
        elif KIND == "ninja": me.materials[i] = plain("tyre", ((.022, .022, .023), 0, .85)) if n == "005" else plain("mirror") if n == "021" else plain("ninja_" + (n or "steel"), LOOKS.get(n, ((.02, .02, .02), 0, .5)))
        if kind == "tyre": m.name = "tyre"

def take(me, faces):
    bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); keep = set(faces)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
    out = bpy.data.meshes.new("part"); bm.to_mesh(out); bm.free()
    for m in me.materials: out.materials.append(m)
    return out

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SOURCE)
bpy.context.view_layer.update()
raw = list(pieces())
if KIND == "ninja":        # it looks along -x
    for _, me, _ in raw: me.transform(Matrix.Rotation(-math.pi / 2, 4, "Z"))
tyre_f, tyre_r = [next(me for n, me, _ in raw if n.startswith(a) or a in n) for a in (("Object_113", "Object_117") if KIND == "s1000rr" else ("Mesh_0009", "Mesh_0010"))]
def middle(me): lo, hi = bounds(me, range(len(me.polygons))); return (lo + hi) / 2, (hi.z - lo.z) / 2
(cf, rf), (cr, rr) = middle(tyre_f), middle(tyre_r)
k = WHEELBASE / (cf.y - cr.y)
move = Matrix.Scale(k, 4) @ Matrix.Translation(-Vector((cf.x, cf.y - (1 - FRONT) * (cf.y - cr.y), cf.z - rf)))
for _, me, _ in raw: me.transform(move)
AXLE_F, AXLE_R = move @ cf, move @ cr
RAKE = math.radians({"s1000rr": 23.1, "ninja": 24.5}[KIND])
print("scale", round(k, 4), "axles", AXLE_F, AXLE_R, "radii", rf * k, rr * k)
groups = {}
for n, me, bones in raw:
    for g, faces in (group_bmw if KIND == "s1000rr" else group_ninja)(n, me, bones).items():
        if len(faces): 
            part = take(me, faces); dress(n, part, g.partition("|")[2]); groups.setdefault(g.partition("|")[0], []).append((n, part))
for o in list(bpy.data.objects): bpy.data.objects.remove(o)

made = {}
for g, parts in groups.items():
    obs = []
    for n, me in parts:
        o = bpy.data.objects.new(n, me); bpy.context.collection.objects.link(o); obs.append(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs: o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1: bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active; o.name = g; o.data.name = g; made[g] = o
    lo, hi = bounds(o.data, range(len(o.data.polygons)))
    print("GROUP", g, len(o.data.polygons), [round(c, 2) for c in lo], [round(c, 2) for c in hi], [clean(m.name) for m in o.data.materials][:12])

def verts(g): return [v.co for v in made[g].data.vertices]
def spot(name, at, parent=None):
    e = bpy.data.objects.new(name, None); bpy.context.collection.objects.link(e); e.location = at; e.parent = parent
    print("SPOT", name, [round(c, 3) for c in at]); return e
def origin(o, at): o.data.transform(Matrix.Translation(-at)); o.location = at

# the flat screen
sc = verts("Screen"); lo = Vector([min(c[i] for c in sc) for i in range(3)]); hi = Vector([max(c[i] for c in sc) for i in range(3)])
up = Vector((0, hi.y - lo.y, hi.z - lo.z)); half = up / 2; mid = (lo + hi) / 2; out = Vector((1, 0, 0)).cross(up).normalized() * (0.004 if KIND == "s1000rr" else 0.016)      # the Ninja's model has a second panel in front
wide = (hi.x - lo.x) / 2; bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
f = bm.faces.new([bm.verts.new(mid + out + Vector((x * wide, 0, 0)) + half * y) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
for l, c in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))): l[uv].uv = c
me = bpy.data.meshes.new("Dials"); bm.to_mesh(me); me.materials.append(plain("dials")); dials = bpy.data.objects.new("Dials", me); bpy.context.collection.objects.link(dials)
if KIND == "s1000rr": origin(dials, Vector((0, 0, 0)))
bpy.data.objects.remove(made.pop("Screen")); print("screen", 2 * wide, up.length)

# where the rider holds on: the ends of the bars, a hand's width inwards
steer = Vector((0, -math.sin(RAKE), math.cos(RAKE))); foot = AXLE_F - Vector((0, math.cos(RAKE), math.sin(RAKE))) * 0.030
bars = [c for c in verts("Fork") if c.z > 0.7]
holds = []
for side, tag in ((-1, "L"), (1, "R")):
    end = max(side * c.x for c in bars); tip = [c for c in bars if side * c.x > end - 0.012]; tip = sum(tip, Vector()) / len(tip)
    ring = [c for c in bars if abs(side * c.x - (end - 0.085)) < 0.012 and c.y < tip.y + 0.10 and (c - tip).length < 0.13]
    inner = sum(ring, Vector()) / len(ring)
    holds.append([Vector((abs(p.x), p.y, p.z)) for p in (tip.lerp(inner, 0.62), tip)])
hold, end = [(a + b) / 2 for a, b in zip(*holds)]       # the levers disturb the measure a little, differently on each side
for side, tag in ((-1, "L"), (1, "R")):
    for n, p in (("Grip_", hold), ("GripEnd_", end)): spot(n + tag, Vector((side * p.x, p.y, p.z)) - foot, made["Fork"])
body = verts("Body")
pegs = [c for c in body if -0.27 < c.x < -0.19 and -0.42 < c.y < -0.22 and 0.28 < c.z < 0.50]
peg = sum(pegs, Vector()) / len(pegs); print("peg", len(pegs), [round(min(c[i] for c in pegs), 3) for i in range(3)], [round(max(c[i] for c in pegs), 3) for i in range(3)])
spot("Peg_L", Vector((-0.215, peg.y, peg.z))); spot("Peg_R", Vector((0.215, peg.y, peg.z)))
line = lambda y: max(c.z for c in body if abs(c.x) < 0.05 and abs(c.y - y) < 0.02)
spot("Seat", (0, -0.27, line(-0.27))); print("top line", [(round(y / 20, 2), round(line(y / 20), 3)) for y in range(-14, 9)])
spot("Axis", foot + steer); PIVOT = Vector((0, -0.14, 0.40)); origin(made["Swing"], PIVOT)
for g in ("Fork", "ForkLow"): origin(made[g], foot)
origin(made["Wheel_F"], AXLE_F); origin(made["Wheel_R"], Vector((0, AXLE_R.y, AXLE_R.z)))
for o in made.values():
    for p in o.data.polygons: p.use_smooth = True if KIND == "ninja" and not o.data.has_custom_normals else p.use_smooth
big = [i for i in bpy.data.images if max(i.size) > 2048]
for i in big: i.scale(2048 * i.size[0] // max(i.size), 2048 * i.size[1] // max(i.size))
print("images", [(clean(i.name), tuple(i.size)) for i in bpy.data.images])
if SHOW: exec(open(SHOW).read())
else: bpy.ops.export_scene.gltf(filepath=f"{OUT}/{KIND}.glb", export_format="GLB", export_yup=True, export_apply=True)
