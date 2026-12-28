"""Makes the motorbike rider: leathers with hump, sliders, gloves closed round a handlebar, boots and a full-face helmet.

usage: blender -b --factory-startup --disable-autoexec -P prepare_rider.py -- human_base_meshes_bundle.blend out_folder [preview_prefix]

The body under the leathers is "body_male_realistic" of the Human Base Meshes by Blender Studio (CC0).
Every point's place in the resting pose is stored in the texture coordinates (x and height in the first, forward in the
second, with the kind of surface: 0 leather, 1 glove, 2 boot, 3 hard armour, 4 sole), so that the shader can draw seams
and stripes sharply. rider.json holds the joints and how the hands grip.
"""
import sys, json, math
import bpy, bmesh
import numpy as np
from mathutils import Vector, Matrix
A = sys.argv[sys.argv.index("--") + 1:]
SOURCE, OUT, SHOW = A[0], A[1], A[2] if len(A) > 2 else ""
K = 1.05                         # 1.69 m becomes 1.78 m
bpy.ops.wm.read_factory_settings(use_empty=True)
with bpy.data.libraries.load(SOURCE) as (f, t): t.objects = ["GEO-body_male_realistic"]
src = t.objects[0]; bpy.context.scene.collection.objects.link(src); src.modifiers.clear(); src.location = (0, 0, 0)
P = lambda x, y, z: Vector((-x, -y, z)) * K          # the model looks along -y, the rider along +y: right stays right
# joints on the model's +x side, which becomes the rider's left (-x)
SIDE = {"Shoulder": P(.175, .015, 1.345), "Elbow": P(.290, .004, 1.090), "Wrist": P(.382, -.075, .880), "Hip": P(.090, -.005, .900), "Knee": P(.128, .004, .490),
        "Ankle": P(.172, .055, .085), "Toe": P(.200, -.075, .030)}
MID = {"Hips": P(0, .000, .930), "Spine": P(0, .010, 1.060), "Chest": P(0, .012, 1.200), "Neck": P(0, .015, 1.420), "Head": P(0, -.020, 1.500)}
flip = lambda v: Vector((-v.x, v.y, v.z))

bm = bmesh.new(); bm.from_mesh(src.data)
bmesh.ops.transform(bm, matrix=Matrix.Scale(K, 4) @ Matrix.Rotation(math.pi, 4, "Z"), verts=bm.verts)
NECK = 1.475 * K
r = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, NECK), plane_no=(0, 0.25, 1), clear_outer=True)
bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
bm.normal_update()
co = np.array([v.co[:] for v in bm.verts]); no = np.array([v.normal[:] for v in bm.verts])
near = [[e.other_vert(v).index for e in v.link_edges] for v in bm.verts]
def seg(p, a, b):        # share along a-b and distance from it
    a, b = np.array(a[:]), np.array(b[:]); d = b - a; t = np.clip((p - a) @ d / (d @ d), 0, 1); return t, np.linalg.norm(p - a - t[:, None] * d, axis=1)

mir = co.copy(); mir[:, 0] = -np.abs(mir[:, 0])      # everything as if on the left
wrist, elbow = np.array(SIDE["Wrist"][:]), np.array(SIDE["Elbow"][:])
hand_d = np.array(P(.415, -.110, .795)[:]) - wrist; hand_d /= np.linalg.norm(hand_d)
is_arm = (mir[:, 0] < -.30 * K) & (mir[:, 2] < 1.0 * K); s_hand = (mir - wrist) @ hand_d
hand = is_arm & (s_hand > -0.01); foot = mir[:, 2] < 0.10 * K
# leathers do not show navel and muscles: smooth, most on the trunk
smooth = np.where(hand, 0.0, np.where(foot, 0.35, 0.55))[:, None]
for _ in range(26):
    m = np.array([co[n].mean(0) for n in near]); co += (m - co) * smooth
mir = co.copy(); mir[:, 0] = -np.abs(mir[:, 0]); sx = np.where(co[:, 0] > 0, 1.0, -1.0)
me = bpy.data.meshes.new("t"); 
for v, c in zip(bm.verts, co): v.co = c
bm.normal_update(); no = np.array([v.normal[:] for v in bm.verts]); nom = no.copy(); nom[:, 0] *= -sx

thick = np.where(mir[:, 2] > .95 * K, 0.021, 0.018); thick[is_arm & (s_hand > -.12)] = 0.007; thick[hand] = 0.0; thick[mir[:, 2] < .33 * K] = 0.004      # gloves and boots come on top
bump = lambda c, s: np.exp(-(((mir - np.array(c[:])) / np.array(s)) ** 2).sum(1))
back = np.clip(-nom[:, 1], 0, 1)
hump = bump((0, -.13, 1.335 * K), (.085, .30, .115)) * back
co += no * thick[:, None]
co += np.array([0, -1, 0.10]) * (hump * 0.080)[:, None]
for c, s, a in ((SIDE["Shoulder"] + Vector((-.045, 0, .02)), .055, .014), (SIDE["Elbow"] + Vector((-.02, -.04, 0)), .045, .011), (SIDE["Knee"] + Vector((0, .06, 0)), .060, .012)):
    co += no * (a * bump(c, (s, s, s)))[:, None]
puck = np.clip(1.6 - np.linalg.norm((mir - np.array((SIDE["Knee"] + Vector((-.055, .025, -.02)))[:])) / np.array([.05, .042, .055]), axis=1), 0, 1) ** 0.6 * (nom[:, 0] < -0.1)
co += no * (0.020 * puck)[:, None]

# the hand closes round a bar of 32 mm; below the cuffs of gloves and boots the body shrinks away
knuck = wrist + hand_d * 0.088
along = np.array([0.0, 1.0, 0.0]); along -= hand_d * (along @ hand_d); along /= np.linalg.norm(along)      # towards the thumb
palm = np.cross(hand_d, along); palm *= np.sign(palm[0]) if palm[0] else 1                                # towards the body
RADIUS = 0.0265
new = wrist + (mir - wrist) * 0.3; new[:, 0] *= -sx; co = np.where(hand[:, None], new, co)
ankle, knee_ = np.array(SIDE["Ankle"][:]), np.array(SIDE["Knee"][:]); mir = co.copy(); mir[:, 0] = -np.abs(mir[:, 0])
u = np.clip((mir[:, 2] - ankle[2]) / (knee_[2] - ankle[2]), 0, 1); bone_at = ankle + (knee_ - ankle) * u[:, None]
less = np.interp(mir[:, 2], [.05, .24, .32], [.55, .70, 1.0]); new = bone_at + (mir - bone_at) * less[:, None]; new[:, 0] *= -sx; co = np.where((mir[:, 2] < .32)[:, None], new, co)
for v, c in zip(bm.verts, co): v.co = c
def solid(c, size, turn=None, bm=bm, fine=3):      # an egg on both sides; the remeshing below melts it into the body
    for left in (True, False):
        m = Matrix.Translation(Vector(c)) @ (turn if turn else Matrix()) @ Matrix.Diagonal((*size, 1))
        if not left: m = Matrix.Diagonal((-1, 1, 1, 1)) @ m
        got = bmesh.ops.create_icosphere(bm, subdivisions=fine, radius=1, matrix=m)
        if not left: bmesh.ops.reverse_faces(bm, faces=list({f for v in got["verts"] for f in v.link_faces}))
def rod(a, b, r, r2=None, bm=bm, fine=2):
    a, b = Vector(a), Vector(b); r2 = r2 or r; n = max(2, int((b - a).length / (min(r, r2) * .3)))
    for i in range(n + 1): solid(a.lerp(b, i / n), (r + (r2 - r) * i / n,) * 3, bm=bm, fine=fine)
def basis(x, y, z): return Matrix((x, y, z)).transposed().to_4x4()
toe, ank, knee = SIDE["Toe"], SIDE["Ankle"], SIDE["Knee"]
# padding under the leather, melted into it
solid(knee + Vector((.002, .030, -.005)), (.058, .040, .082)); solid(SIDE["Elbow"] + Vector((-.008, -.016, 0)), (.040, .040, .066)); solid(SIDE["Shoulder"] + Vector((-.012, 0, -.012)), (.062, .066, .070))
for i in range(20):      # collar
    w = i / 20 * math.tau; solid(MID["Neck"] + Vector((math.cos(w) * .064, math.sin(w) * .070, .012 + .014 * -math.sin(w))), (.015, .015, .020))
bm.to_mesh(me); bm.free(); suit = bpy.data.objects.new("Suit", me); bpy.context.scene.collection.objects.link(suit); bpy.data.objects.remove(src)
bpy.context.view_layer.objects.active = suit; suit.select_set(True)
def apply(kind, **kw):
    m = suit.modifiers.new("m", kind)
    for k_, v_ in kw.items(): setattr(m, k_, v_)
    bpy.ops.object.modifier_apply(modifier=m.name)
apply("REMESH", mode="VOXEL", voxel_size=0.0065, use_smooth_shade=True)
apply("SMOOTH", factor=0.5, iterations=8)
apply("DECIMATE", ratio=min(1.0, 36000 / (2 * len(suit.data.polygons))))
print("suit triangles", sum(len(p.vertices) - 2 for p in suit.data.polygons))

# gloves, boots, soles and armour: bodies of their own, each with its kind of surface and the bones that carry it
GEAR = []
def piece(name, kind, bm_, weigh, voxel=0, triangles=0):
    m = bpy.data.meshes.new(name); bm_.to_mesh(m); bm_.free(); o = bpy.data.objects.new(name, m); bpy.context.scene.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT"); bpy.context.view_layer.objects.active = o; o.select_set(True)
    if voxel:
        for t_, kw in (("REMESH", dict(mode="VOXEL", voxel_size=voxel, use_smooth_shade=True)), ("SMOOTH", dict(factor=0.5, iterations=3)), ("DECIMATE", dict(ratio=0.5))):
            if t_ == "DECIMATE": kw["ratio"] = min(1.0, triangles / (2 * len(o.data.polygons)))
            x = o.modifiers.new("m", t_)
            for k_, v_ in kw.items(): setattr(x, k_, v_)
            bpy.ops.object.modifier_apply(modifier=x.name)
    for p in o.data.polygons: p.use_smooth = True
    print(name, "triangles", sum(len(p.vertices) - 2 for p in o.data.polygons)); GEAR.append((o, kind, weigh))
at = lambda s_, a_, h_: Vector(knuck + hand_d * s_ + along * a_ + palm * h_)
turned = basis(hand_d, along, palm); W, E = Vector(wrist), SIDE["Elbow"]; up_arm = (E - W).normalized()
def with_hand(p):      # share of the hand, the rest goes to the forearm
    w = min(max(((np.array(p[:]) - wrist) @ hand_d + 0.030) / 0.035, 0), 1); return {"Hand": w, "ForeArm": 1 - w}
g = bmesh.new(); FINGERS = ((.0305, .0100), (.0102, .0104), (-.0102, .0101), (-.0295, .0091))
for a_, r in FINGERS:
    rod(at(-.078, a_ * .62, .013), at(-.004, a_, .004), .0150, r + .0018, bm=g)
    end = 4.0 if a_ < .02 else 3.7
    for i in range(34): t = i / 33 * end; solid(at(math.sin(t) * RADIUS, a_ * (1 - .05 * t / end), RADIUS - math.cos(t) * RADIUS), (r * (1 - .10 * i / 33) * (1.07 if i in (10, 11, 12, 22, 23, 24) else 1),) * 3, bm=g, fine=2)
solid(at(-.048, .002, .017), (.044, .037, .017), turned, bm=g); solid(at(-.050, .030, .016), (.030, .016, .016), turned, bm=g)
rod(at(-.066, .026, .012), at(-.034, .046, .030), .0150, .0135, bm=g); rod(at(-.034, .046, .030), at(-.008, .043, .056), .0128, .0110, bm=g)
rod(W + up_arm * .000, W + up_arm * .035, .0330, .0375, bm=g, fine=3); rod(W + up_arm * .035, W + up_arm * .105, .0430, .0530, bm=g, fine=4)      # the gauntlet reaches over the sleeve
piece("Gloves", 1, g, with_hand, 0.0026, 15000)
g = bmesh.new(); solid(at(-.006, .001, -.0085), (.017, .040, .0095), turned, bm=g); solid(at(-.046, .000, -.0065), (.018, .024, .0085), turned, bm=g)
for a_, r in FINGERS:
    t = .82; solid(at(math.sin(t) * (RADIUS + r * .72), a_, RADIUS - math.cos(t) * (RADIUS + r * .72)), (.0100, r * .74, .0046), basis(hand_d * math.cos(t) + palm * math.sin(t), along, np.array(palm) * math.cos(t) - hand_d * math.sin(t)), bm=g, fine=2)
piece("Knuckles", 3, g, lambda p: {"Hand": 1})
g = bmesh.new(); solid(W + up_arm * .070 + Vector(palm) * -.046, (.020, .012, .034), basis(np.array(palm), along, np.array(up_arm)), bm=g, fine=2); piece("Cuff guard", 3, g, lambda p: {"ForeArm": 1})

F = Vector((toe.x - ank.x, toe.y - ank.y, 0)).normalized(); O = Vector((-F.y, F.x, 0)); O = O if O.x < 0 else -O; Q = Vector((ank.x, ank.y, 0)); turned = basis(F, O, Vector((0, 0, 1)))
foot_at = lambda f_, o_, z_: Q + F * f_ + O * o_ + Vector((0, 0, z_)); shin = (knee - ank).normalized(); shaft = lambda up_, f_=0, o_=0: ank + shin * up_ + F * f_ + O * o_
def with_foot(p): w = min(max((0.150 - p.z) / 0.060, 0), 1); return {"Foot": w, "Shin": 1 - w}
g = bmesh.new(); S3 = lambda c, z: solid(c, z, turned, bm=g)
S3(foot_at(.150, .004, .040), (.066, .045, .034)); S3(foot_at(.115, .002, .046), (.075, .045, .040)); S3(foot_at(.070, 0, .056), (.075, .040, .050)); S3(foot_at(-.012, 0, .052), (.052, .038, .056)); S3(foot_at(.175, .002, .034), (.044, .040, .027))
rod(foot_at(.060, 0, .078), foot_at(.014, 0, .128), .038, .046, bm=g, fine=3); rod(shaft(-.010, -.004), shaft(.075, -.004), .042, .048, bm=g, fine=3); rod(shaft(.075, -.004), shaft(.215, -.012), .050, .064, bm=g, fine=4)
for up_ in (.052, .030): rod(shaft(up_, .044, -.028), shaft(up_, .044, .028), .014, bm=g)      # the leather that folds at the ankle
piece("Boots", 2, g, with_foot, 0.0036, 13000)
g = bmesh.new(); f3 = lambda c, z, k_=2: solid(c, z, turned, bm=g, fine=k_)
f3(shaft(.150, .046), (.022, .037, .078), 3); piece("Shin plates", 3, g, lambda p: {"Shin": 1})
g = bmesh.new()
for side_ in (1, -1): f3(foot_at(.004, .043 * side_, .098), (.024, .009, .024)); f3(shaft(.085, .000, .050 * side_), (.013, .007, .055))
f3(foot_at(-.056, 0, .060), (.017, .032, .036)); piece("Hinges", 3, g, with_foot)
g = bmesh.new(); f3(foot_at(.150, .047, .032), (.038, .010, .013)); f3(foot_at(.110, 0, .083), (.030, .026, .010)); piece("Toe sliders", 3, g, lambda p: {"Foot": 1})
def sole(z0, z1, u0, u1, grow):      # a flat plate in the outline of a boot, from heel to toe
    n = 28; ring = []
    for i in range(n + 1):
        f_ = u0 + (u1 - u0) * (0.5 - 0.5 * math.cos(i / n * math.pi)); q = (f_ + .066) / .286
        wide = float(np.interp(q, [0, .04, .12, .28, .45, .68, .82, .93, .98, 1], [.0, .021, .034, .035, .033, .047, .046, .034, .020, .0])) + grow; ring.append((f_, wide, .004 * math.sin(q * math.pi)))
    loop = [(f_, w_ + o_) for f_, w_, o_ in ring] + [(f_, -w_ + o_) for f_, w_, o_ in reversed(ring)]
    for left in (True, False):
        flip3 = lambda v: v if left else Vector((-v.x, v.y, v.z)); lift = lambda f_: max(0, f_ - .13) ** 2 * 2.2
        rows = [[g.verts.new(flip3(foot_at(f_ * (1 - e), o_ * (1 - e * 3), z_ + lift(f_)))) for f_, o_ in loop] for z_, e in ((z0, .03), (z0 + .003, 0), (z1, 0), (z1 + .002, .04))]
        fs = [g.faces.new((a_[i], a_[(i + 1) % len(loop)], b_[(i + 1) % len(loop)], b_[i])) for a_, b_ in zip(rows, rows[1:]) for i in range(len(loop))] + [g.faces.new(rows[0]), g.faces.new(rows[-1])]
    
g = bmesh.new(); sole(-.004, .013, -.066, .220, .001); sole(-.012, -.003, -.064, .010, .000); sole(-.012, -.003, .075, .214, -.001); bmesh.ops.recalc_face_normals(g, faces=g.faces[:]); piece("Soles", 4, g, lambda p: {"Foot": 1})
g = bmesh.new(); solid(knee + Vector((-.055, .022, -.020)), (.017, .036, .050), Matrix.Rotation(math.radians(-24), 4, "Z"), bm=g); piece("Knee sliders", 3, g, lambda p: {"Shin": .5, "Thigh": .5})
g = bmesh.new(); solid(SIDE["Elbow"] + Vector((-.041, -.018, -.004)), (.012, .026, .044), Matrix.Rotation(math.radians(14), 4, "Y"), bm=g); piece("Elbow sliders", 3, g, lambda p: {"ForeArm": .6, "UpperArm": .4})
g = bmesh.new(); solid(SIDE["Shoulder"] + Vector((-.055, 0, .008)), (.018, .034, .052), Matrix.Rotation(math.radians(24), 4, "Y"), bm=g); piece("Shoulder cups", 3, g, lambda p: {"UpperArm": .75, "Collar": .25})

# the helmet: smooth union of a few bodies, its surface found along rays from the middle
HELM = MID["Head"] + Vector((0, .034, .058)) ; ell = lambda p, c, r: (lambda q: (np.linalg.norm(q, axis=1) - 1) * np.linalg.norm(q, axis=1) / np.maximum(np.linalg.norm(q / np.array(r), axis=1), 1e-6))((p - np.array(c)) / np.array(r))
def smin(a, b, k): h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1); return b + (a - b) * h - k * h * (1 - h)
def helmet(p):
    d = ell(p, (0, -.012, .018), (.126, .154, .130))
    d = smin(d, ell(p, (0, .062, -.058), (.098, .098, .066)), .06)
    d = smin(d, ell(p, (0, -.040, -.055), (.112, .108, .072)), .05)
    q = p - np.array([0, -.128, .062]); q[:, 2] += 0.30 * (p[:, 1] + .128)
    d = smin(d, ell(q, (0, 0, 0), (.088, .056, .020)), .030)
    return np.maximum(d, -(p[:, 2] + .112) * 1.0)
bpy.ops.mesh.primitive_uv_sphere_add(segments=112, ring_count=72, radius=1); helm = bpy.context.object; helm.name = "Helmet"
ray = np.array([v.co[:] for v in helm.data.vertices]); ray /= np.linalg.norm(ray, axis=1)[:, None]; lo = np.full(len(ray), .02); hi = np.full(len(ray), .30)
for _ in range(40): m = (lo + hi) / 2; ins = helmet(ray * m[:, None]) < 0; lo = np.where(ins, m, lo); hi = np.where(ins, hi, m)
hp = ray * lo[:, None]
for v, c in zip(helm.data.vertices, hp): v.co = c
for p in helm.data.polygons: p.use_smooth = True
print("helmet size", hp.max(0) - hp.min(0)); helm.location = HELM

# skeleton
arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig")); bpy.context.scene.collection.objects.link(arm); bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode="EDIT")
grip = knuck + palm * RADIUS
def bone(n, a, b, parent=None):
    e = arm.data.edit_bones.new(n); e.head = a; e.tail = b; e.roll = 0
    if parent: e.parent = arm.data.edit_bones[parent]
bone("Hips", MID["Hips"], MID["Spine"]); bone("Spine", MID["Spine"], MID["Chest"], "Hips"); bone("Chest", MID["Chest"], MID["Neck"], "Spine"); bone("Neck", MID["Neck"], MID["Head"], "Chest"); bone("Head", MID["Head"], MID["Head"] + Vector((0, 0, .15)), "Neck")
joints = {k_: list(v_) for k_, v_ in MID.items()}
for tag, g in (("L", lambda v: Vector(v)), ("R", lambda v: flip(Vector(v)))):
    J = {k_: g(v_) for k_, v_ in SIDE.items()}; joints.update({k_ + "_" + tag: list(v_) for k_, v_ in J.items()})
    bone("Collar_" + tag, g((-.03, 0, 1.385 * K)), J["Shoulder"], "Chest"); bone("UpperArm_" + tag, J["Shoulder"], J["Elbow"], "Collar_" + tag); bone("ForeArm_" + tag, J["Elbow"], J["Wrist"], "UpperArm_" + tag)
    bone("Hand_" + tag, J["Wrist"], g(knuck), "ForeArm_" + tag); bone("Thigh_" + tag, J["Hip"], J["Knee"], "Hips"); bone("Shin_" + tag, J["Knee"], J["Ankle"], "Thigh_" + tag); bone("Foot_" + tag, J["Ankle"], J["Toe"], "Shin_" + tag)
    joints["Grip_" + tag] = list(g(grip)); joints["GripAxis_" + tag] = list(g(along)); joints["HandWay_" + tag] = list(g(hand_d)); joints["Collar_" + tag] = list(g((-.03, 0, 1.385 * K)))
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.object.select_all(action="DESELECT"); suit.select_set(True); arm.select_set(True); bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
bare = [v.index for v in suit.data.vertices if sum(g.weight for g in v.groups) < 0.5]; print("points without a bone", len(bare), "of", len(suit.data.vertices))
hx = suit.vertex_groups      # a hand is stiff, and so is a boot below the ankle
for v in suit.data.vertices:
    m = Vector((-abs(v.co.x), v.co.y, v.co.z)); tag = "R" if v.co.x > 0 else "L"
    if m.x < -.30 * K and m.z < 1.0 * K:
        w = min(max(((np.array(m[:]) - wrist) @ hand_d + 0.025) / 0.04, 0), 1)
        if w > 0:
            for g in v.groups: g.weight *= 1 - w
            hx["Hand_" + tag].add([v.index], w, "ADD")
for o, kind, weigh in GEAR:
    for v in o.data.vertices:
        tag = "R" if v.co.x > 0 else "L"
        for n_, w in weigh(Vector((-abs(v.co.x), v.co.y, v.co.z))).items():
            if w > 0: (o.vertex_groups.get(n_ + "_" + tag) or o.vertex_groups.new(name=n_ + "_" + tag)).add([v.index], w, "REPLACE")
def store(o, kind):
    while o.data.uv_layers: o.data.uv_layers.remove(o.data.uv_layers[0])
    one, two = o.data.uv_layers.new(name="At"), o.data.uv_layers.new(name="Ahead")
    for l in o.data.loops: c = o.data.vertices[l.vertex_index].co; one.data[l.index].uv = (c.x, c.z); two.data[l.index].uv = (c.y, kind)
store(suit, 0)
for o, kind, _ in GEAR: store(o, kind)
bpy.ops.object.select_all(action="DESELECT")
for o, _, _ in GEAR: o.select_set(True)
suit.select_set(True); bpy.context.view_layer.objects.active = suit; bpy.ops.object.join(); print("rider triangles", sum(len(p.vertices) - 2 for p in suit.data.polygons))
helm.parent = arm; vg = helm.vertex_groups.new(name="Head"); vg.add(range(len(helm.data.vertices)), 1.0, "ADD"); helm.modifiers.new("a", "ARMATURE").object = arm
store(helm, 0)
for o in (suit, helm): o.data.materials.clear(); o.data.materials.append(bpy.data.materials.new(o.name))
bpy.context.view_layer.update()
# the game's axes: x right, y up, -z ahead
json.dump({k_: [round(v_[0], 4), round(v_[2], 4), round(-v_[1], 4)] for k_, v_ in joints.items()}, open(OUT + "/rider.json", "w"), indent=0)
bpy.ops.export_scene.gltf(filepath=OUT + "/rider.glb", export_format="GLB", export_yup=True, export_animations=False, export_apply=False)
if SHOW:
    sc = bpy.context.scene; sc.render.engine = "BLENDER_WORKBENCH"; sc.display.shading.show_cavity = True; sc.render.resolution_x = sc.render.resolution_y = 800; arm.hide_render = True
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = "ORTHO"
    for i, (at, look, size) in enumerate((((0, 5, .9), (0, 0, .9), 1.95), ((-5, 0, .9), (0, 0, .9), 1.95), ((-2, -4, 2), (0, 0, 1.2), 1.1), ((-2, 1.2, 1.0), (-.43, .1, .84), .28), ((-2, 3, 2.2), (0, 0, 1.4), .8), ((-3, 2, .9), (-.2, 0, .14), .55))):
        cam.location = at; cam.rotation_euler = (Vector(look) - Vector(at)).to_track_quat("-Z", "Y").to_euler(); cam.data.ortho_scale = size; sc.render.filepath = f"{SHOW}_{i}.png"; bpy.ops.render.render(write_still=True)
