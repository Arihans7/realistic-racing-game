"""What the prepare scripts share: reading a download, fewer triangles, putting parts together, turned tyres, baked shading. Runs inside Blender."""
import hashlib, math, os, sys
import bpy
import numpy as np
from car_parts import mat

def read(o, shift, scale=1.0):
    """Corners and normals of every triangle, in car coordinates (x right, y ahead, z up), and its material's name."""
    me = o.data
    m = np.array(o.matrix_world)
    v = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", v)
    v = (v.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3]) * (-scale, -scale, scale) + shift
    me.calc_loop_triangles()          # some downloads have faces with four corners
    lt = np.empty(len(me.loop_triangles) * 3, int); me.loop_triangles.foreach_get("loops", lt)
    lv = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", lv)
    n = np.empty(len(me.loops) * 3); me.corner_normals.foreach_get("vector", n)
    n = n.reshape(-1, 3) @ np.linalg.inv(m[:3, :3]) * (-1, -1, 1)
    k = np.empty(len(me.loop_triangles), int); me.loop_triangles.foreach_get("material_index", k)
    return v[lv[lt]].reshape(-1, 3, 3), (n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9))[lt].reshape(-1, 3, 3), k, [x.name.removeprefix("old ") for x in me.materials]

def loose(v):
    """Which connected piece each triangle belongs to."""
    _, ids = np.unique(np.round(v.reshape(-1, 3), 4), axis=0, return_inverse=True)
    t = ids.reshape(-1, 3)
    par = np.arange(t.max() + 1)
    while True:
        new = par.copy()
        for q in range(3): np.minimum.at(new, t[:, q], par[t].min(1))
        new = new[new]
        if (new == par).all(): return np.unique(par[t[:, 0]], return_inverse=True)[1]
        par = new

def mesh(v, n):
    key = np.round(np.hstack([v.reshape(-1, 3) * 1e4, n.reshape(-1, 3) * 50])).astype(np.int64)
    spot, first, inv = np.unique(key[:, :3], axis=0, return_index=True, return_inverse=True)
    f = inv.reshape(-1, 3)
    good = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])
    me = bpy.data.meshes.new("t")
    me.from_pydata(v.reshape(-1, 3)[first].tolist(), [], f[good].tolist())
    me.polygons.foreach_set("use_smooth", np.ones(int(good.sum()), bool))
    if len(me.polygons) == good.sum(): me.normals_split_custom_set(n[good].reshape(-1, 3).tolist())
    o = bpy.data.objects.new("t", me)
    bpy.context.scene.collection.objects.link(o)
    return o

def upright(v, n):
    """Thin edges can pick up the normals of their far side, which shine pure white in the game: those get the direction of their own face."""
    face = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    face /= np.maximum(np.linalg.norm(face, axis=1, keepdims=True), 1e-12)
    wrong = (n * face[:, None]).sum(2) < 0.15
    return v, np.where(wrong[..., None], face[:, None], n)

def lighter(v, n, share):
    """Fewer triangles, but shaded with the normals of the full model."""
    if share >= 1 or len(v) < 40: return upright(v, n)
    keep = os.environ.get("CAR_CACHE")             # a folder: pieces reduced once are not worked out again
    if keep:
        keep = os.path.join(keep, hashlib.sha1(v.tobytes() + n.tobytes() + repr(share).encode()).hexdigest() + ".npz")
        if os.path.exists(keep):
            with np.load(keep) as z: return z["v"], z["n"]
    full, less = mesh(v, n), mesh(v, n)
    d = less.modifiers.new("d", "DECIMATE"); d.ratio = share
    w = less.modifiers.new("n", "DATA_TRANSFER"); w.object = full; w.use_loop_data = True
    w.data_types_loops = {"CUSTOM_NORMAL"}; w.loop_mapping = "POLYINTERP_LNORPROJ"
    me = bpy.data.meshes.new_from_object(less.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.calc_loop_triangles()
    c = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", c)
    lt = np.empty(len(me.loop_triangles) * 3, int); me.loop_triangles.foreach_get("loops", lt)
    lv = np.empty(len(me.loops), int); me.loops.foreach_get("vertex_index", lv)
    cn = np.empty(len(me.loops) * 3); me.corner_normals.foreach_get("vector", cn)
    for o in (full, less): bpy.data.objects.remove(o)
    v, n = upright(c.reshape(-1, 3)[lv[lt]].reshape(-1, 3, 3), cn.reshape(-1, 3)[lt].reshape(-1, 3, 3))
    if keep: np.savez(keep, v=v, n=n)
    return v, n

def make(name, items, at=(0, 0, 0)):
    """items: list of (triangles, normals, uv or None, material)."""
    v = np.concatenate([i[0].reshape(-1, 3) for i in items]) - np.array(at)
    n = np.concatenate([i[1].reshape(-1, 3) for i in items])
    uv = np.concatenate([(i[2] if i[2] is not None else np.stack([i[0][..., 0] + i[0][..., 1] * 0.37, i[0][..., 2] + i[0][..., 1] * 0.61], -1)).reshape(-1, 2) for i in items])
    kinds = list(dict.fromkeys(i[3] for i in items))
    idx = np.concatenate([np.full(len(i[0]), kinds.index(i[3])) for i in items])
    key = np.round(np.hstack([v * 1e4, uv * 1e4, n * 60, np.repeat(idx, 3)[:, None]])).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    f = inv.reshape(-1, 3)
    good = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])
    me = bpy.data.meshes.new(name)
    for k in kinds: me.materials.append(mat(k))
    me.from_pydata(v[first].tolist(), [], f[good].tolist())
    me.polygons.foreach_set("material_index", idx[good])
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", uv[first][f[good]].ravel())
    me.normals_split_custom_set_from_vertices(n[first].tolist())
    o = bpy.data.objects.new(name, me)
    o.location = at
    bpy.context.scene.collection.objects.link(o)
    print("PART", name.ljust(14), len(me.polygons), "triangles", {i[3]: len(i[0]) for i in items})
    return o

def plate_uv(v):
    lo, hi = v.reshape(-1, 3).min(0), v.reshape(-1, 3).max(0)
    return np.stack([(v[..., 0] - lo[0]) / (hi[0] - lo[0]), (v[..., 2] - lo[2]) / (hi[2] - lo[2])], -1)

def lathe(points, material, side, tile=0, segments=72):
    """points: (radius, offset outwards) along the profile; visible from the left of the direction of travel."""
    p = np.array(points)
    if tile:       # round the corners
        for _ in range(1):
            p = np.vstack([p[:1], np.stack([p[:-1] * 0.75 + p[1:] * 0.25, p[:-1] * 0.25 + p[1:] * 0.75], 1).reshape(-1, 2), p[-1:]])
    d = np.gradient(p, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True)
    flat = np.stack([d[:, 1], -d[:, 0]], 1)                         # normal in (radius, offset)
    far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]; far /= far[-1]
    a = np.arange(segments + 1) / segments * math.tau
    at = lambda i, j: np.array([side * p[j, 1], math.cos(a[i]) * p[j, 0], math.sin(a[i]) * p[j, 0]])
    no = lambda i, j: np.array([side * flat[j, 1], math.cos(a[i]) * flat[j, 0], math.sin(a[i]) * flat[j, 0]])
    v, n, uv = [], [], []
    for i in range(segments):
        for j in range(len(p) - 1):
            for tri in (((i, j), (i + 1, j), (i, j + 1)), ((i + 1, j), (i + 1, j + 1), (i, j + 1))):
                tri = tri if side > 0 else tri[::-1]
                v.append([at(*c) for c in tri]); n.append([no(*c) for c in tri]); uv.append([(c[0] / segments * max(tile, 1), far[c[1]]) for c in tri])
    v, n, uv = np.array(v), np.array(n), np.array(uv)
    face = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0])
    wrong = (face * n.mean(1)).sum(1) < 0
    v[wrong], n[wrong], uv[wrong] = v[wrong][:, ::-1], n[wrong][:, ::-1], uv[wrong][:, ::-1]
    return v, n, uv, material

def finish(out):
    """Bakes the shading, writes ground_shade.png and the model. Returns the parts by name."""
    if "draft" in sys.argv: return save(out)
    # shading baked into the corners: how much open sky each spot sees, with the road below
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 96
    try:
        pref = bpy.context.preferences.addons["cycles"].preferences
        pref.compute_device_type = "OPTIX"; pref.get_devices()
        for d in pref.devices: d.use = True
        sc.cycles.device = "GPU"
    except Exception as e: print("bakes on the processor:", e)
    sc.world = bpy.data.worlds.new("w")
    sc.world.light_settings.distance = 0.9
    parts = {o.name: o for o in sc.objects if o.type == "MESH"}
    bpy.ops.mesh.primitive_plane_add(size=9.6, location=(0, 0, 0))
    road = bpy.context.object
    def bake(o, seen, **how):
        for x in sc.objects: x.hide_render = x not in seen
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True); bpy.context.view_layer.objects.active = o
        bpy.ops.object.bake(type="AO", **how)
    shell_parts = [parts[n] for n in ("Body", "Interior", "SteeringWheel", "Lights_Head", "Lights_Brake")]
    wheels = [o for n, o in parts.items() if n[:5] in ("Wheel", "Calip")]
    for n, o in parts.items():
        if n in ("Dials", "Glass"): continue
        o.data.color_attributes.new("Shade", "FLOAT_COLOR", "POINT")
        o.data.color_attributes.active_color = o.data.color_attributes["Shade"]
        # a wheel turns, so it must not carry the shadow of the arch above it
        bake(o, [o] if o in wheels else shell_parts + wheels + [road], target="VERTEX_COLORS")
        c = np.empty(len(o.data.vertices) * 4, np.float32); o.data.color_attributes["Shade"].data.foreach_get("color", c)
        if n in ("Interior", "SteeringWheel"):        # the game shades the cabin itself as well: only half of it from here
            c = c.reshape(-1, 4); c[:, :3] = np.sqrt(c[:, :3]); o.data.color_attributes["Shade"].data.foreach_set("color", c.ravel())
        print("SHADE", n.ljust(14), "darkest %.2f, middle %.2f" % (c.reshape(-1, 4)[:, 0].min(), np.median(c.reshape(-1, 4)[:, 0])))
    img = bpy.data.images.new("ground", 512, 512, alpha=True, float_buffer=False)
    m = bpy.data.materials.new("road"); m.use_nodes = True
    node = m.node_tree.nodes.new("ShaderNodeTexImage"); node.image = img; m.node_tree.nodes.active = node
    road.data.materials.append(m)
    sc.world.light_settings.distance = 3.0
    middle = np.concatenate([np.array(parts["Body"].bound_box)[:, 1]])
    road.location.y = (middle.min() + middle.max()) / 2           # the game lays the picture under the middle of the body
    bpy.context.view_layer.update()
    bake(road, shell_parts + wheels + [road], target="IMAGE_TEXTURES")
    px = np.empty(512 * 512 * 4, np.float32); img.pixels.foreach_get(px); px = px.reshape(-1, 4)
    px[:, 3] = np.clip(1 - px[:, 0], 0, 1); px[:, :3] = 0
    img.pixels.foreach_set(px.ravel()); img.filepath_raw = os.path.join(os.path.dirname(os.path.abspath(out)), "ground_shade.png"); img.file_format = "PNG"; img.save()
    bpy.data.objects.remove(road)
    for x in sc.objects: x.hide_render = False
    save(out)
    return parts

def save(out):
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_image_format="NONE", export_yup=True, export_apply=False, export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    return {o.name: o for o in bpy.context.scene.objects if o.type == "MESH"}

def beam_down(tree, x, y, top=3.0):
    """Height of the surface below this spot."""
    from mathutils import Vector
    hit = tree.ray_cast(Vector((x, y, top)), Vector((0, 0, -1)))
    return hit[0].z if hit[0] else None

def tree_of(v):
    from mathutils.bvhtree import BVHTree
    return BVHTree.FromPolygons(v.reshape(-1, 3).tolist(), np.arange(len(v) * 3).reshape(-1, 3).tolist())

def sticker(tree, middle, right, up, size, material, steps=(24, 16), lift=0.003, uv=(0, 0, 1, 1)):
    """A picture laid onto the bodywork: a fine grid thrown at it from outside. right and up span the picture as the viewer sees it."""
    from mathutils import Vector
    right, up, middle = Vector(right).normalized(), Vector(up).normalized(), Vector(middle)
    into = up.cross(right).normalized()
    p, n = {}, {}
    for i in range(steps[0] + 1):
        for j in range(steps[1] + 1):
            hit = tree.ray_cast(middle + right * (i / steps[0] - 0.5) * size[0] + up * (j / steps[1] - 0.5) * size[1], into, 0.6)
            if hit[0]:
                m = hit[1] if hit[1].dot(into) < 0 else -hit[1]
                p[i, j], n[i, j] = hit[0] - into * lift, m
    v, no, t = [], [], []
    for i in range(steps[0]):
        for j in range(steps[1]):
            c = ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))
            if not all(k in p for k in c) or max((p[c[a]] - p[c[b]]).length for a, b in ((0, 1), (1, 2), (2, 3), (3, 0))) > 4 * max(size[0] / steps[0], size[1] / steps[1]): continue
            for tri in ((c[0], c[1], c[2]), (c[0], c[2], c[3])):
                v.append([p[k][:] for k in tri]); no.append([n[k][:] for k in tri])
                t.append([(uv[0] + (uv[2] - uv[0]) * k[0] / steps[0], uv[1] + (uv[3] - uv[1]) * k[1] / steps[1]) for k in tri])
    return np.array(v), np.array(no), np.array(t), material
