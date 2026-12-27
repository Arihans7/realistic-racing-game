"""Blender: shrinks the scans to game size. usage: blender -b --factory-startup -P prepare_props.py -- <models_dir> <out_dir> <name> ...
Rocks are simplified. See PLANTS for how plants shrink."""
import bpy, sys, os, shutil, time
import numpy as np
SRC, OUT, *NAMES = sys.argv[sys.argv.index("--") + 1:]
ROCKS = {"namaqualand_boulder_02": 3000, "namaqualand_boulder_03": 3000, "namaqualand_boulder_04": 3000}
# name: (variants to keep, how leaves shrink, triangles for leaves, triangles for wood)
# cards: every leaf becomes one flat two-triangle card, then a share is kept. simplify: long curved blades are only simplified.
# patch: twenty-four clumps joined into one patch about two metres wide.
PLANTS = {"shrub_02": ("abcd", "simplify", 3400, 0), "wild_rooibos_bush": ("abc", "cards", 2000, 700), "searsia_lucida": ("ace", "cards", 5000, 1800),
          "grass_medium_01": (["tall_a", "mid_b", "mid_c"], "patch", 95, 0), "grass_medium_02": ("bce", "patch", 105, 0),
          "island_tree_01": ("", "cards", 24000, 8000), "island_tree_02": ("", "cards", 22000, 8000)}
def tris(o): o.data.calc_loop_triangles(); return len(o.data.loop_triangles)
def simplify(o, target):
    n = tris(o)
    if n > target:
        m = o.modifiers.new("d", "DECIMATE"); m.ratio = target / n
        bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier=m.name)
def islands(me):
    e = np.empty(len(me.edges) * 2, np.int32); me.edges.foreach_get("vertices", e); e = e.reshape(-1, 2)
    lab = np.arange(len(me.vertices))
    while True:
        low = np.minimum(lab[e[:, 0]], lab[e[:, 1]]); new = lab.copy()
        np.minimum.at(new, e[:, 0], low); np.minimum.at(new, e[:, 1], low); new = new[new]
        if (new == lab).all(): return lab
        lab = new
def arrays(me):
    me.calc_loop_triangles(); T = len(me.loop_triangles)
    v = np.empty(T * 3, np.int32); me.loop_triangles.foreach_get("vertices", v)
    l = np.empty(T * 3, np.int32); me.loop_triangles.foreach_get("loops", l)
    uv = np.empty(len(me.loops) * 2, np.float32); me.uv_layers[0].data.foreach_get("uv", uv)
    co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co)
    return v, uv.reshape(-1, 2)[l].astype(np.float64), co.reshape(-1, 3)[v].astype(np.float64)
def cards(o, target):
    """One flat card per leaf: the smallest rectangle round the leaf on the picture, carried over to where the leaf hangs."""
    me = o.data; v, uv, co = arrays(me); _, inv = np.unique(islands(me)[v], return_inverse=True); inv = inv.ravel(); n = inv.max() + 1
    cnt = np.bincount(inv).astype(float); mean = lambda x: np.bincount(inv, x, n) / cnt
    um = np.stack([mean(uv[:, k]) for k in (0, 1)], 1); pm = np.stack([mean(co[:, k]) for k in range(3)], 1)
    d = uv - um[inv]; q = co - pm[inv]
    uu, vv, uw = mean(d[:, 0] ** 2), mean(d[:, 1] ** 2), mean(d[:, 0] * d[:, 1]); det = np.maximum(uu * vv - uw ** 2, 1e-18)
    du = np.stack([mean(d[:, 0] * q[:, k]) for k in range(3)], 1); dv = np.stack([mean(d[:, 1] * q[:, k]) for k in range(3)], 1)
    U = (du * vv[:, None] - dv * uw[:, None]) / det[:, None]; V = (dv * uu[:, None] - du * uw[:, None]) / det[:, None]
    best = None
    for ang in (np.zeros(n), 0.5 * np.arctan2(2 * uw, uu - vv)):
        c, s_ = np.cos(ang), np.sin(ang); a = d[:, 0] * c[inv] + d[:, 1] * s_[inv]; b = -d[:, 0] * s_[inv] + d[:, 1] * c[inv]
        lo = np.full((n, 2), 1e9); hi = -lo
        for k, w in enumerate((a, b)): np.minimum.at(lo[:, k], inv, w); np.maximum.at(hi[:, k], inv, w)
        area = np.prod(hi - lo, 1); box = np.stack([lo[:, 0], lo[:, 1], hi[:, 0], hi[:, 1], c, s_], 1)
        best = (area, box) if best is None else (np.minimum(area, best[0]), np.where((area < best[0] * 0.98)[:, None], box, best[1]))
    x0, y0, x1, y1, c, s_ = best[1].T
    share = min(target / (2 * n), 1.0); keep = np.random.default_rng(3).random(n) < share; grow = min(max(0.9 / share ** 0.5, 1.0), 2.2)
    P, T = [], []
    for a, b in ((x0, y0), (x1, y0), (x1, y1), (x0, y1)):
        e, f = a * c - b * s_, a * s_ + b * c
        P.append(pm + (U * e[:, None] + V * f[:, None]) * grow); T.append(um + np.stack([e, f], 1))
    P = np.stack(P, 1)[keep].reshape(-1, 3); T = np.stack(T, 1)[keep].reshape(-1, 2); m = len(P) // 4
    new = bpy.data.meshes.new(me.name + "_cards"); new.from_pydata(P.tolist(), [], np.arange(m * 4).reshape(-1, 4).tolist())
    new.uv_layers.new(name=me.uv_layers[0].name).data.foreach_set("uv", T.astype(np.float32).ravel()); new.materials.append(me.materials[0])
    o.data = new; print("PART leaves %d -> %d, each x%.2f" % (n, m, grow))
def biggest(o, share):
    """Drops the smallest twigs."""
    import bmesh
    me = o.data; lab = islands(me); ids, inv, cnt = np.unique(lab, return_inverse=True, return_counts=True)
    keep = cnt >= np.quantile(cnt, 1 - share); bm = bmesh.new(); bm.from_mesh(me); bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in np.flatnonzero(~keep[inv.ravel()])], context="VERTS"); bm.to_mesh(me); bm.free()
def soft_normals(o):
    """Leaves shade as one crown: their normals lean outward from its middle."""
    me = o.data; co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    lo, hi = co.min(0), co.max(0); mid = (lo + hi) / 2; mid[2] = lo[2] + (hi[2] - lo[2]) * 0.3
    out = (co - mid) / np.maximum(hi - lo, 0.01); out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-6)
    me.normals_split_custom_set_from_vertices((out + [0, 0, 0.25]).tolist())
def patch(obs, name):
    """Twenty-four clumps scattered over about two metres make one patch; three different patches."""
    rng = np.random.default_rng(5); made = []
    for k in range(3):
        bits = []
        for j in range(24):
            c = obs[(k + j) % len(obs)].copy(); c.data = c.data.copy(); bpy.context.collection.objects.link(c)
            a, r = rng.random() * 6.283, 1.15 * rng.random() ** 0.5
            c.location = (r * np.cos(a), r * np.sin(a), 0); c.rotation_euler = (0, 0, rng.random() * 6.283); c.scale = [1.4 + 0.8 * rng.random()] * 3
            bits.append(c)
        bpy.ops.object.select_all(action="DESELECT")
        for c in bits: c.select_set(True)
        bpy.context.view_layer.objects.active = bits[0]; bpy.ops.object.join(); bits[0].name = "%s_patch_%s" % (name, "abc"[k]); made.append(bits[0])
    for o in obs: bpy.data.objects.remove(o)
    return made
def only(o):
    bpy.ops.object.select_all(action="DESELECT"); o.select_set(True); bpy.context.view_layer.objects.active = o
for name in NAMES:
    t0 = time.time(); bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name, name + ".gltf"))
    obs = [o for o in bpy.data.objects if o.type == "MESH"]; before = sum(tris(o) for o in obs); done = []
    if name in ROCKS:
        for o in obs: simplify(o, ROCKS[name]); done.append(o)
    else:
        want, how, leaf, wood = PLANTS[name]
        picked = [o for o in obs if not want or any(o.name.replace("_LOD0", "").endswith("_" + w) for w in want)]
        for o in [x for x in obs if x not in picked]: bpy.data.objects.remove(o)
        for o in picked:
            only(o); base = o.name.replace("_LOD0", "")
            if len(o.data.materials) > 1:
                bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.separate(type="MATERIAL"); bpy.ops.object.mode_set(mode="OBJECT")
            parts = [x for x in bpy.context.selected_objects if x.type == "MESH"]
            woody = [p for p in parts if not any(k in p.data.materials[0].name for k in ("leaves", "leaf")) and len(parts) > 1]
            leafy = [p for p in parts if p not in woody]
            for p in leafy:
                (cards if how == "cards" else simplify)(p, leaf // max(len(leafy), 1))
                if how != "patch": soft_normals(p)
            for p in woody:
                if tris(p) > 100000: biggest(p, 0.2)
                simplify(p, wood // max(len(woody), 1))
            bpy.ops.object.select_all(action="DESELECT")
            for p in parts: p.select_set(True)
            bpy.context.view_layer.objects.active = parts[0]
            if len(parts) > 1: bpy.ops.object.join()
            r = bpy.context.view_layer.objects.active; r.name = base; done.append(r)
    if name in PLANTS and PLANTS[name][1] == "patch":
        for o in done: o.location = (0, 0, 0)
        done = patch(done, name)
        for o in done: only(o); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True); soft_normals(o)
    for o in done:   # stand each on its own base centre
        only(o); bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        c = np.empty(len(o.data.vertices) * 3, np.float32); o.data.vertices.foreach_get("co", c); c = c.reshape(-1, 3)
        lo, hi = c.min(0), c.max(0); c -= [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2] if name in ROCKS else 0]
        o.data.vertices.foreach_set("co", c.ravel()); o.data.update()
    out = os.path.join(OUT, name); os.makedirs(out, exist_ok=True)
    tex = os.path.join(SRC, name, "textures"); first = not os.path.exists(os.path.join(out, name + ".glb"))
    for f in os.listdir(tex) if first else []: shutil.copy(os.path.join(tex, f), os.path.join(out, f))
    bpy.ops.object.select_all(action="DESELECT")
    for o in done: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), use_selection=True, export_image_format="NONE", export_apply=True, export_animations=False)
    print("PROP %s %d -> %d tris, %d variants, %.0f s, %s" % (name, before, sum(tris(o) for o in done), len(done), time.time() - t0, sorted(os.listdir(tex))))
