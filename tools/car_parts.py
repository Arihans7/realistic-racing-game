"""Building blocks for car cabins, shared by the prepare scripts. Runs inside Blender."""
import math
import bpy, bmesh
from mathutils import Matrix, Vector

mats = {}
def mat(name):
    if name not in mats: mats[name] = bpy.data.materials.new(name)
    return mats[name]

parts = []
def add(bm, material, smooth=True, m=Matrix()):
    me = bpy.data.meshes.new("p")
    bm.transform(m)
    for f in bm.faces: f.smooth = smooth
    bm.to_mesh(me); bm.free()
    me.materials.append(mat(material))
    o = bpy.data.objects.new("p", me)
    bpy.context.scene.collection.objects.link(o)
    parts.append(o)
    return o

def box(size, at, material, bevel=0.004, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    if bevel: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, min(size) * 0.45), segments=3, profile=0.6, affect="EDGES")
    return add(bm, material, True, Matrix.Translation(at) @ (rot or Matrix()))

def tube(points, radius, material, closed=False, sides=14, flat=1.0, m=Matrix()):
    """A round (or flattened) bar along a line of points."""
    bm = bmesh.new()
    pts = [Vector(p) for p in points]
    rings = []
    for i, p in enumerate(pts):
        a = pts[i - 1] if i or closed else pts[0]
        c = pts[(i + 1) % len(pts)] if i < len(pts) - 1 or closed else pts[-1]
        way = (c - a).normalized()
        side = way.cross(Vector((0, 0, 1)) if abs(way.z) < 0.95 else Vector((0, 1, 0))).normalized()
        up = side.cross(way)
        r = radius[i] if isinstance(radius, (list, tuple)) else radius
        rings.append([bm.verts.new(p + side * math.cos(q / sides * math.tau) * r + up * math.sin(q / sides * math.tau) * r * flat) for q in range(sides)])
    for i in range(len(rings) - (0 if closed else 1)):
        u, w = rings[i], rings[(i + 1) % len(rings)]
        for q in range(sides): bm.faces.new((u[q], u[(q + 1) % sides], w[(q + 1) % sides], w[q]))
    if not closed:
        bm.faces.new(rings[0]); bm.faces.new(rings[-1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return add(bm, material, True, m)

def disc(r, h, at, material, axis="Z", segments=40, m=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=r, radius2=r, depth=h)
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges if len(e.link_faces) == 2 and abs(e.link_faces[0].normal.dot(e.link_faces[1].normal)) < .5], offset=min(h * .3, .003), segments=2, affect="EDGES")
    rot = {"Z": Matrix(), "X": Matrix.Rotation(math.pi / 2, 4, "Y"), "Y": Matrix.Rotation(math.pi / 2, 4, "X")}[axis]
    return add(bm, material, True, m or Matrix.Translation(at) @ rot)

def join(name, extra=(), at=Vector((0, 0, 0)), turn=Matrix()):
    global parts
    todo = parts + list(extra)
    bpy.ops.object.select_all(action="DESELECT")
    for o in todo: o.select_set(True)
    bpy.context.view_layer.objects.active = todo[-1]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = name
    o.matrix_world = Matrix.Translation(at) @ turn
    if not o.data.uv_layers: o.data.uv_layers.new(name="UVMap")
    parts = []
    print("PART", name.ljust(14), sum(len(p.vertices) - 2 for p in o.data.polygons), "triangles")
    return o

def steering_wheel(at, lean, grip="suede"):
    """Built facing the driver round its own axis: x right, y up along the rim, z towards the driver. lean: degrees back from upright."""
    rim = []
    for i in range(72):
        a = i / 72 * math.tau
        p = Vector((math.cos(a) * 0.172, math.sin(a) * 0.164, 0))
        if p.y < -0.125: p.y = -0.125 - (-0.125 - p.y) * 0.18      # flat bottom
        rim.append(p)
    tube(rim, [0.0165 if abs(math.sin(i / 72 * math.tau)) < 0.55 else 0.0145 for i in range(72)], grip, closed=True)
    tube([p * 1.0 + Vector((0, 0, 0.0)) for p in rim[17:20]], 0.0158, "red")                          # top marker
    for side in (-1, 1):
        tube([(side * 0.045, 0.004, -0.012), (side * 0.10, 0.010, -0.006), (side * 0.168, 0.012, 0)], [0.022, 0.017, 0.014], "carbon", flat=0.45)
        tube([(side * 0.028, -0.045, -0.012), (side * 0.045, -0.09, -0.006), (side * 0.060, -0.130, 0)], [0.013, 0.010, 0.010], "carbon", flat=0.6)
        box((0.030, 0.105, 0.005), (side * 0.125, 0.045, -0.040), "black", 0.002, Matrix.Rotation(side * math.radians(-14), 4, "Z"))   # shift paddles
        disc(0.0085, 0.012, (side * 0.075, 0.016, 0.004), "metal"); disc(0.0085, 0.012, (side * 0.100, 0.018, 0.004), "red" if side < 0 else "metal")
    disc(0.058, 0.032, (0, 0, -0.008), "leather"); disc(0.040, 0.036, (0, 0, -0.008), "black"); disc(0.016, 0.039, (0, 0, -0.008), "metal")
    tube([(0, 0, -0.02), (0, 0, -0.16)], 0.024, "black")
    join("SteeringWheel", at=Vector(at), turn=Matrix.Rotation(math.radians(90 - lean), 4, "X"))            # facing back (-y in Blender) and a little up

def dial_screen(at, lean=14, half=(0.145, 0.039)):
    """The instrument screen: one flat face with its own UVs, drawn live by the game."""
    me = bpy.data.meshes.new("Dials")
    w2, h2 = half
    me.from_pydata([(-w2, 0, -h2), (w2, 0, -h2), (w2, 0, h2), (-w2, 0, h2)], [], [(0, 1, 2, 3)])
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [0, 0, 1, 0, 1, 1, 0, 1])
    me.materials.append(mat("screen"))
    dials = bpy.data.objects.new("Dials", me)
    bpy.context.scene.collection.objects.link(dials)
    dials.matrix_world = Matrix.Translation(at) @ Matrix.Rotation(math.radians(-lean), 4, "X")
