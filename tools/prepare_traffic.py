"""Turns the downloaded everyday vehicles into the game's traffic: badges, lettering and hidden parts off, real size, four separate wheels, few triangles, one mesh for the distance.
blender -b --factory-startup --disable-autoexec -P tools/prepare_traffic.py -- <folder of downloads> <id> assets/cars/traffic [draft]
Every corner carries: UV.x = kind + roughness, UV.y = baked shading, UV2 = place in the lamp picture (below 0: none), colour = its own colour."""
import math, os, re, sys
import bpy
import numpy as np
from mathutils import Matrix, Vector
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from car_build import lathe, lighter, loose, tree_of, upright
from car_parts import mat

folder, ID, out = sys.argv[sys.argv.index("--") + 1:][:3]
out = os.path.abspath(out)
DRAFT = "draft" in sys.argv
PLAIN, PAINT, CHROME, FRONT, REAR, LEFT, RIGHT, CABIN, TYRE, RIM, PANE = range(11)
WINDOW, COVER = 20, 21                    # these two go into the part "Glass"; from afar a window is a PANE
BLINK = 30                                # becomes LEFT or RIGHT
NEAR, FAR = 41000, 5200
if ID == "prado": NEAR = 39000      # its holes get their old surface back on top                   # triangles
CARS = {        # file, length in metres, turn so that the nose points to -Y
	"civic": ("honda_civic_type_r_-98_free_asset", 4.18, 0), "crown": ("toyota_crown_super_deluxe_mild_hybrid", 5.03, 0),
	"victoria": ("free_ford_crown_victoria_2005", 5.38, 0), "prado": ("tayota_prado_2010_3d_model", 4.76, 0), "van": ("retro_van", 4.83, 0),
	"fuso": ("2006_mitsubishi_fuso", 5.40, 0), "bus": ("generic_town_bus", 11.97, -90)}
CUTS = {"civic": [("Glass_02", 2, .735), ("Glass_02", 2, .80), ("Mirror_MAT", 0, .72), ("Mirror_MAT", 0, -.72)], "crown": [("TaillightsOuter", 2, .945)],
	"victoria": [("Material.050", 2, .80)], "van": [("Paint_body", 2, z) for z in (.886, .93, .97, 1.013)]}
RUBBER, DARK, WHITE = (.018, .018, .019), (.022, .022, .024), (.72, .73, .73)
AMBER, RED = (.62, .16, .005), (.36, .006, .004)
PLATE = (.62, .63, .58)

# --- what each piece becomes: (kind, colour or None for its own, roughness), or None: gone. n: number in the name, c: middle, s: size, x: |middle x|, t: triangles
def civic(n, m, c, s, x, t, col):
	small = s.max() < .3
	if small and ((x < .06 and c[1] > 1.88 and .6 < c[2] < .7) or (x < .06 and c[1] < -1.94 and .87 < c[2] < .98) or (.3 < x < .62 and c[1] < -1.94 and .65 < c[2] < .73) or (x > .82 and -1.06 < c[1] < -.7 and .4 < c[2] < .5)): return None
	if m == "Tire_MAT": return TYRE, RUBBER, .85
	if "Wheel" in n: return RIM, (.62, .63, .65) if s[2] > .4 or s.max() < .1 else (.20, .20, .21), .35
	if m == "Body_MAT": return (PLAIN, PLATE, .5) if .4 < s[0] < .45 and s[2] < .1 else (PAINT, None, .3)
	if m == "Glass_02_MAT":
		if c[1] > 0: return BLINK, AMBER, .15
		return "tail"
	if m == "Glass_MAT": return (WINDOW, None, .05) if c[2] > .9 else (COVER, None, .05) if c[1] > 0 else (CHROME, (.8, .8, .8), .1)
	if m == "Mirror_MAT":
		if .35 < c[1] < .5: return CHROME, (.8, .8, .8), .03
		return None if c[1] < 0 else "head"
	if m == "Silver_MAT": return CHROME, (.55, .55, .56), .25
	return (CABIN if -1.7 < c[1] < 1.05 and c[2] > .3 and x < .75 and s.max() < 1.4 else PLAIN), DARK, .6

def crown(n, m, c, s, x, t, col):
	if m in ("Toyota_Logo", "Material.001", "Wheel") or n in ("186", "180", "182", "64") or n in ("86", "90", "131", "135"): return None
	if m == "LicensePlate": return PLAIN, PLATE, .5
	if m == "Paint": return (PLAIN, DARK, .5) if n == "82" else (PAINT, None, .3)
	if m == "Windshield": return WINDOW, None, .05
	if m in ("Blinker", "Blinker.001") or n == "14": return BLINK, "tex", .15
	if m in ("Headlight", "Fog_Light"): return FRONT, "tex", .1
	if m == "TaillightsOuter": return "outer"
	if m in ("StopBack", "TailingsInner1", "TaillightsInner2"): return REAR, "tex", .15
	if m in ("Chrome", "material_0"): return CHROME, (.62, .62, .63), .15
	if m == "Mirror": return CHROME, (.8, .8, .8), .03
	if m == "Crown": return (PLAIN, DARK, .4) if s[2] > .09 else (CHROME, (.62, .62, .63), .2)
	if m in ("Seats", "Carpet"): return CABIN, (.09, .085, .08), .9
	return (CABIN if m not in ("Caders", "Black") else PLAIN), DARK, .55

def victoria(n, m, c, s, x, t, col):
	if x < .05 and s.max() < .13 and t in (542, 320): return None
	if m == "Material.071": return PAINT, None, .3
	if m == "Material.088": return TYRE, RUBBER, .85
	if m == "Material.089": return RIM, (.55, .56, .58), .35
	if m == "Material.091": return WINDOW, None, .05
	if m == "Material.093": return PLAIN, PLATE, .5
	if m == "Material.050": return "lamp"
	if m == "Material.051": return CHROME, (.35, .35, .36), .3
	if m == "Material.092": return CHROME, (.62, .62, .63), .15
	return PLAIN, DARK, .5

def prado(n, m, c, s, x, t, col):
	n = int(n)
	if n in (52, 54, 56, 68, 70, 114, 128, 146, 164, 182): return None
	hub = s.max() < .9 and x > .65 and c[2] < .8 and 1.0 < abs(c[1]) < 1.85
	if m == "Car_chrome" and hub and c[2] < .5: return None
	if n in (90, 92): return PLAIN, RUBBER, .85
	if m == "Car_tires": return TYRE, RUBBER, .85
	if m == "Car_Rims_color": return RIM, (.30, .31, .32), .35
	if n in (124, 142, 160, 178): return RIM, DARK, .5
	if m in ("silver", "Silver"): return RIM, (.40, .40, .41), .4
	if m == "Car_paint": return PAINT, None, .3
	if m == "Architectural_Glass": return WINDOW, None, .05
	if n == 72: return COVER, None, .05
	if n == 62 or n in (42, 44): return FRONT, (.72, .73, .74), .12
	if n in (102, 106): return BLINK, AMBER, .15
	if n == 104: return None
	if n == 74: return (BLINK, (.55, .50, .46), .1) if x > .3 else (REAR, RED, .12)
	if m == "Car_Back_glass": return REAR, RED, .12
	if m == "Agnus_logo": return PLAIN, (PLATE if t == 1148 else DARK), .5
	if m in ("Car_chrome", "Car_Chrome_int"): return CHROME, (.62, .62, .63), .15
	if m == "material" or n == 94: return CABIN, (.05, .047, .045), .8
	return PLAIN, DARK, .55

def van(n, m, c, s, x, t, col):
	if m in ("Smoke", "Logo") or n in ("28", "31", "71", "73", "75", "76", "77"): return None
	if m == "Tire": return TYRE, RUBBER, .85
	if m == "material": return RIM, (.30, .30, .31), .5
	if m == "Wheel_cap": return RIM, (.6, .6, .61), .2
	if n in ("84", "85"): return RIM, (.25, .25, .26), .4
	if m == "Paint_body": return "stripes"
	if m == "Number": return PLAIN, PLATE, .5
	if m == "Windows_glass": return WINDOW, None, .05
	if m == "Bump": return (CHROME, (.42, .42, .43), .42) if s[0] > 1.5 else (PLAIN, DARK, .6)
	if m == "Light_signal": return BLINK, AMBER, .15
	if m == "Light_stop": return REAR, RED, .15
	if m == "Light_glass.001": return (BLINK, AMBER, .2) if c[1] > 0 else (REAR, RED, .2)
	if m == "Light_glass": return (COVER, None, .05) if c[1] > 0 and not (c[2] < .74 and c[2] > .66) else None
	if m == "Mirror": return (FRONT, (.72, .73, .74), .1) if c[1] > 2 else (CHROME, (.8, .8, .8), .05)
	if m in ("Frame.001", "Interior_2"): return CHROME, (.30, .30, .31), .4
	if m in ("Interior_1", "Interior_4") and n in ("52", "54"): return CABIN, (.05, .045, .04), .85
	return PLAIN, DARK, .55

def fuso(n, m, c, s, x, t, col):
	base = re.sub(r"\d+$", "", m)
	if base == "8-chrome" or base == "8-bl_bulb" or n == "27": return None
	if base in ("8-tire", "8-tire_bacl"): return TYRE, RUBBER, .85
	if base == "8-alu": return (RIM, (.42, .43, .44), .4) if n in ("73", "80", "92", "102") else (CHROME, (.45, .46, .47), .4)
	if base in ("Croco_Black_", "Croco_Black_Ski"):
		cab = n in ("61", "88", "98") or (n == "30" and t > 7000) or (n == "4" and c[1] > 1.4 and c[2] > 1.5)
		return (PAINT, None, .3) if cab else (PLAIN, WHITE, .35)
	if n in ("71", "81"): return PLAIN, (.16, .165, .17), .6
	if n == "33": return CHROME, (.6, .6, .61), .2
	if base == "8-Body": return PLAIN, (.60, .61, .61), .4
	if base == "8-orange": return (BLINK, AMBER, .2) if n != "18" else (PLAIN, AMBER, .2)
	if base == "8-fl_glass": return COVER, None, .05
	if base in ("8-fl_mirror", "8-fl_bulb"): return FRONT, (.70, .71, .72), .12
	if m == "Fire": return BLINK, AMBER, .15
	if base == "8-bl_red_glass": return REAR, RED, .15
	if base == "8-bl_orange_gla": return BLINK, AMBER, .15
	if base == "8-plate": return PLAIN, PLATE, .5
	if base == "8-glass": return WINDOW, None, .05
	if base == "8-inside": return CABIN, (.08, .08, .085), .85
	if m.startswith("Black_") : return CHROME, (.8, .8, .8), .03
	return PLAIN, DARK, .6

def bus(n, m, c, s, x, t, col):
	if m.startswith("16168") or m == "light": return None
	if m in ("material", "material_4"): return "wheel"
	if c[1] > 5.6 and .5 < c[2] < 1.05 and x > .4 and s[0] < .6 and s[2] < .35 and m in ("glass", "material_7", "standard11111", "standard"): return FRONT, (.72, .73, .74), .12
	if n == "3" or m == "standard11": return PLAIN, (.05, .05, .052), .3
	if m == "glass": return WINDOW, None, .05
	if m in ("standard111", "standard1111"): return (BLINK, AMBER, .2) if c[1] > 0 or c[2] > 1.26 else (REAR, RED, .2)
	if m == "standard21": return PAINT, None, .3
	if m == "standard2": return PLAIN, (.72, .42, .04), .3
	if m in ("standard", "standard11111"): return PLAIN, WHITE, .3
	if m == "seat": return CABIN, (.20, .015, .012), .8
	if m == "wood": return CABIN, (.16, .10, .05), .7
	if m == "chrome": return CHROME, (.6, .6, .61), .2
	if m == "material_7": return PLAIN, (.22, .24, .25), .45
	return PLAIN, (.03, .03, .032), .55

# --- reading
linear = lambda c: np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
pictures = {}
def picture(m):
	"""The colour picture of a material: name and rows of pixels from the bottom, as stored."""
	for l in (l for node in m.node_tree.nodes if node.type == "BSDF_PRINCIPLED" for l in node.inputs["Base Color"].links):
		todo, seen = [l.from_node], []
		while todo:
			q = todo.pop()
			if q.type == "TEX_IMAGE" and q.image:
				i = q.image
				if i.name not in pictures:
					px = np.empty(i.size[0] * i.size[1] * 4, np.float32); i.pixels.foreach_get(px)
					pictures[i.name] = px.reshape(i.size[1], i.size[0], 4)[..., :3]
				return i.name
			for s in q.inputs: todo += [k.from_node for k in s.links]
	return None

def cut(a, axis, at):
	"""Splits the triangles that cross a plane."""
	d = a[:, :, axis] - at
	up = d > 0
	cross = up.any(1) & ~up.all(1) & (np.abs(d).min(1) > -1)
	r, dr, u = a[cross], d[cross], up[cross]
	if not len(r): return a
	lone = np.where(u.sum(1) == 1, u.argmax(1), (~u).argmax(1))
	k = (lone[:, None] + np.arange(3)) % 3
	r, dr = np.take_along_axis(r, k[:, :, None], 1), np.take_along_axis(dr, k, 1)
	p = r[:, 0] + (r[:, 1] - r[:, 0]) * (dr[:, 0] / (dr[:, 0] - dr[:, 1]))[:, None]
	q = r[:, 0] + (r[:, 2] - r[:, 0]) * (dr[:, 0] / (dr[:, 0] - dr[:, 2]))[:, None]
	new = np.concatenate([np.stack([r[:, 0], p, q], 1), np.stack([p, r[:, 1], r[:, 2]], 1), np.stack([p, r[:, 2], q], 1)])
	area = np.linalg.norm(np.cross(new[:, 1, :3] - new[:, 0, :3], new[:, 2, :3] - new[:, 0, :3]), axis=1)
	return np.concatenate([a[~cross], new[area > 1e-9]])

bpy.ops.wm.read_factory_settings(use_empty=True)
name, LENGTH, turn = CARS[ID]
bpy.ops.import_scene.gltf(filepath=os.path.join(folder, name + ".glb"))
spin = np.array(Matrix.Rotation(math.radians(turn + 180), 3, "Z"))      # afterwards x is right, y ahead, z up
raw = []
for o in [o for o in bpy.data.objects if o.type == "MESH"]:
	me = o.data; me.calc_loop_triangles()
	w = np.array(o.matrix_world)
	get = lambda what, key, size, kind=float: (lambda a: (what.foreach_get(key, a), a)[1])(np.empty(len(what) * size, kind))
	lt, lv = get(me.loop_triangles, "loops", 3, int), get(me.loops, "vertex_index", 1, int)
	v = (get(me.vertices, "co", 3).reshape(-1, 3) @ w[:3, :3].T + w[:3, 3]) @ spin.T
	nor = get(me.corner_normals, "vector", 3).reshape(-1, 3) @ np.linalg.inv(w[:3, :3]) @ spin.T
	nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9)
	uv = get(me.uv_layers[0].data, "uv", 2).reshape(-1, 2) if me.uv_layers else np.zeros((len(me.loops), 2))
	raw.append((o.name, me.materials[0], np.concatenate([v[lv[lt]], nor[lt], uv[lt]], 1).reshape(-1, 3, 8)))
everything = np.concatenate([a[..., :3].reshape(-1, 3) for _, m, a in raw if m.name != "Smoke"])
lo, hi = everything.min(0), everything.max(0)
SCALE = LENGTH / (hi[1] - lo[1])
for o in list(bpy.data.objects): bpy.data.objects.remove(o)

class Piece:
	def __init__(self, v, n, kind, colour, rough, uv=None, image=None):
		self.v, self.n, self.kind, self.rough, self.uv, self.image = v, n, kind, rough, uv, image
		self.colour = np.broadcast_to(np.array(colour if colour is not None and not isinstance(colour, str) else (1, 1, 1), float), (len(v), 3)).copy()

pieces = []
for obj, m, a in raw:
	a = a.copy(); a[..., :3] = (a[..., :3] - ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2])) * SCALE
	for pattern, axis, at in CUTS.get(ID, []):
		if m.name.startswith(pattern) and (m.name != "Glass_MAT"): a = cut(a, axis, at)
	mn, num = re.sub(r"^old ", "", m.name), (obj.split("_")[-1] if obj.startswith("Object_") else obj)
	which = loose(a[..., :3])
	if (ID, mn) == ("van", "Paint_body"): which = which * 0
	image = picture(m)
	order = np.argsort(which, kind="stable"); edges = np.r_[0, np.cumsum(np.bincount(which))]
	for i in range(len(edges) - 1):
		p = a[order[edges[i]:edges[i + 1]]]
		v, n, uv = p[..., :3], p[..., 3:6], p[..., 6:]
		q = v.reshape(-1, 3); c, s = (q.min(0) + q.max(0)) / 2, q.max(0) - q.min(0)
		what = globals()[ID](num, mn, c, s, abs(c[0]), len(v), None)
		if what is None: continue
		mid = v.mean(1)
		put = lambda sel, *k: pieces.append(Piece(v[sel], n[sel], k[0], k[1], k[2], uv[sel] if k[1] == "tex" else None, image)) if sel.any() else None
		every = np.ones(len(v), bool)
		if what == "tail":           # one red glass; a band at the bottom blinks
			band = (mid[:, 2] > .735) & (mid[:, 2] < .80)
			put(band, BLINK, AMBER, .15); put(~band, REAR, RED, .15)
		elif what == "head":
			outer = (np.abs(mid[:, 0]) > .72) & (len(v) > 1000)
			put(outer, BLINK, (.72, .55, .35), .12); put(~outer, FRONT, (.72, .73, .74), .1)
		elif what == "lamp":
			if c[1] > 0:
				side = uv.mean(1)[:, 0] < .38
				put(side, BLINK, "tex", .15); put(~side, FRONT, "tex", .1)
			else:
				low = mid[:, 2] < .80
				put(low, BLINK, "tex", .15); put(~low, REAR, "tex", .15)
		elif what == "outer":
			put(mid[:, 2] > .945, BLINK, "tex", .15); put(mid[:, 2] <= .945, REAR, "tex", .15)
		elif what == "stripes":
			z = mid[:, 2]
			for a0, a1, colour in ((-9, .886, None), (.886, .93, (.45, .15, .09)), (.93, .97, (.74, .10, .09)), (.97, 1.013, (.90, .50, .11)), (1.013, 9, (.90, .83, .74))):
				put((z >= a0) & (z < a1), PAINT if colour is None else PLAIN, None if colour is None else tuple(linear(np.array(colour))), .35)
		elif what == "wheel":        # tyre and rim share one picture
			px = pictures[image]; u = uv.mean(1) % 1
			col = px[(u[:, 1] * px.shape[0]).astype(int), (u[:, 0] * px.shape[1]).astype(int)]
			blue = col[:, 2] > col[:, 0] + .12
			put(blue, RIM, (.46, .47, .48), .4); put(~blue, TYRE, RUBBER, .85)
		else: put(every, *what)

# --- own wheels for the crown
def own_wheel(side):
	got = []
	r, half = .312, .098
	for points, kind, colour, rough in (([(.205, .06), (.215, .088), (.262, half), (.298, .085), (r, .062), (r, -.062), (.298, -.085), (.262, -half), (.20, -.088)], TYRE, RUBBER, .85),
			([(.207, .074), (.196, .070), (.190, .040), (.186, .010), (.10, .030), (.062, .052), (.058, .060), (.0, .062)], RIM, (.50, .51, .52), .3)):
		v, n, _, _ = lathe(points, "", side, 1 if kind == TYRE else 0, 48)
		got.append((v, n, kind, colour, rough))
	from car_parts import box
	for i in range(20):
		a = i / 20 * math.tau
		turn = Matrix.Rotation(a, 4, "X")
		b = box((.016, .014, .125), (0, 0, 0), "x", .003)
		me = b.data; me.calc_loop_triangles()
		v = np.array([[me.vertices[k].co for k in t.vertices] for t in me.loop_triangles]); n = np.array([[t.normal] * 3 for t in me.loop_triangles])
		lean = np.array((Matrix.Translation((side * .046, 0, 0)) @ turn @ Matrix.Translation((0, 0, .125)) @ Matrix.Rotation(-side * .16, 4, "Y")))
		got.append((v @ lean[:3, :3].T + lean[:3, 3], n @ lean[:3, :3].T, RIM, (.62, .63, .64), .25))
		bpy.data.objects.remove(b)
	return got
if ID == "crown":
	tyres = next(a for o, m, a in raw if m.name == "Wheel")[..., :3]
	tyres = (tyres - ((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2])) * SCALE
	for sx in (-1, 1):
		for sy in (-1, 1):
			q = tyres.reshape(-1, 3); q = q[(np.sign(q[:, 0]) == sx) & (np.sign(q[:, 1]) == sy)]
			hub = (q.min(0) + q.max(0)) / 2; hub[2] = .312
			for v, n, *k in own_wheel(sx): pieces.append(Piece(v + hub, n, *k))

# --- a red or amber lamp belongs to a side
for p in list(pieces):
	if p.kind == BLINK:
		right = p.v.mean(1)[:, 0] > 0
		if right.any() and not right.all():
			q = Piece(p.v[right], p.n[right], RIGHT, None, p.rough, p.uv[right] if p.uv is not None else None, p.image); q.colour = p.colour[right]; pieces.append(q)
			p.v, p.n, p.colour, p.uv, p.kind = p.v[~right], p.n[~right], p.colour[~right], p.uv[~right] if p.uv is not None else None, LEFT
		else: p.kind = RIGHT if right.all() else LEFT

# --- the inside of the wheel arches is not painted
for sx in (-1, 1):
	for sy in (-1, 1):
		q = [p.v.reshape(-1, 3) for p in pieces if p.kind == TYRE]; q = np.concatenate(q); q = q[(np.sign(q[:, 0]) == sx) & (np.sign(q[:, 1]) == sy)]
		hub, r, edge = (q.min(0) + q.max(0)) / 2, np.ptp(q[:, 2]) / 2, np.abs(q[:, 0]).max()
		for p in [p for p in pieces if p.kind == PAINT]:
			mid = p.v.mean(1)
			under = (np.hypot(mid[:, 1] - hub[1], mid[:, 2] - hub[2]) < r * (1.25 if ID == "civic" else 1.45)) & (np.sign(mid[:, 0]) == sx) & (np.abs(mid[:, 0]) < edge - {"victoria": .12, "civic": .14}.get(ID, .05)) & (np.abs(p.n.mean(1)[:, 0]) < .75)
			if under.any():
				pieces.append(Piece(p.v[under], p.n[under], PLAIN, DARK, .8))
				p.v, p.n, p.colour = p.v[~under], p.n[~under], p.colour[~under]
pieces = [p for p in pieces if len(p.v)]

# --- what nobody can see from outside goes
solid = [p for p in pieces if p.kind < WINDOW]
tree = tree_of(np.concatenate([p.v for p in solid]))
rng = np.random.default_rng(4)
way = rng.normal(size=(26, 3)); way /= np.linalg.norm(way, axis=1, keepdims=True)
way = way[way[:, 2] > -.18]; ways = [Vector(w) for w in way]
before = sum(len(p.v) for p in pieces)
import hashlib
store = os.environ.get("CAR_CACHE")
store = store and os.path.join(store, "seen_" + hashlib.sha1(b"".join(p.v.tobytes() for p in solid)).hexdigest() + ".npz")
known = np.load(store) if store and os.path.exists(store) else {}
kept = {}
for number, p in enumerate(solid):
	face = np.cross(p.v[:, 1] - p.v[:, 0], p.v[:, 2] - p.v[:, 0]); face /= np.maximum(np.linalg.norm(face, axis=1, keepdims=True), 1e-12)
	mid = p.v.mean(1)
	seen = np.zeros(len(mid), bool)
	for i in range(len(mid)) if str(number) not in known else ():
		m, f = Vector(mid[i]), Vector(face[i])
		for w in ways:
			if tree.ray_cast(m + (f if f.dot(w) > 0 else -f) * .0015, w)[0] is None:
				seen[i] = True
				break
	_, ids = np.unique(np.round(p.v.reshape(-1, 3), 4), axis=0, return_inverse=True)
	ids = ids.reshape(-1, 3)
	for _ in range(2):           # and their neighbours stay, so that no holes open at a grazing look
		near = np.zeros(ids.max() + 1, bool); near[ids[seen]] = True; seen = near[ids].any(1)
	if str(number) in known: seen = known[str(number)]
	kept[str(number)] = seen
	p.v, p.n, p.colour = p.v[seen], p.n[seen], p.colour[seen]
	if p.uv is not None: p.uv = p.uv[seen]
pieces = [p for p in pieces if len(p.v)]
if store and not known: np.savez(store, **kept)
print("SEEN", ID, before, "->", sum(len(p.v) for p in pieces))

# --- fewer triangles: the larger a piece, the more it gives
size = lambda p: np.ptp(p.v.reshape(-1, 3), axis=0).max()
def fit(items, budget, weight):
	n = np.array([len(p.v) for p in items], float); w = np.array([weight(p) for p in items]); free = np.array([p.uv is None for p in items])
	a, b = 1., 2000.
	for _ in range(40):
		c = (a + b) / 2
		if (n * np.where(free, np.minimum(1, c * w / np.sqrt(n)), 1)).sum() > budget: b = c
		else: a = c
	return np.where(free, np.minimum(1, a * w / np.sqrt(n)), 1)
def smooth(v, soft=.80):
	"""Normals from the triangles themselves, the large ones counting most: a flat door stays flat up to its rolled edge."""
	face = np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0]); area = np.linalg.norm(face, axis=1)
	flat = face / np.maximum(area, 1e-12)[:, None]
	_, ids = np.unique(np.round(v.reshape(-1, 3), 4), axis=0, return_inverse=True)
	order = np.argsort(ids, kind="stable"); tri = order // 3
	start = np.r_[0, np.cumsum(np.bincount(ids))]
	n = np.empty((len(v) * 3, 3))
	for i in range(len(start) - 1):
		at = order[start[i]:start[i + 1]]; t = tri[start[i]:start[i + 1]]
		near = flat[t] @ flat[t].T > soft
		n[at] = near @ face[t]
	return (n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)).reshape(-1, 3, 3)
def reduced(p, share):
	"""Reducing sometimes throws a corner far off the surface: then less is taken away; what still sticks out goes, and the hole gets its old surface back."""
	if share >= 1 or len(p.v) < 40: return p.v
	full = tree_of(p.v); far = max(.006, .012 * size(p))
	for again in range(4):
		v, _ = lighter(p.v, p.n, min(share * 1.12 ** again, .98))
		off = np.array([max(full.find_nearest(Vector(q))[3] for q in (*t, t.mean(0), (t[0] + t[1]) / 2, (t[1] + t[2]) / 2, (t[2] + t[0]) / 2)) for t in v])
		if (off < far).all(): break
	if (off < far).all(): return v
	v = v[off < far]
	if share < .12 or not len(v): return v              # from afar nobody sees the hole
	tree, mid = tree_of(v), p.v.mean(1)
	lost = np.array([tree.find_nearest(Vector(m))[3] > .02 for m in mid])
	for m in mid[lost][::3]: lost |= np.abs(mid - m).max(1) < .025
	return np.concatenate([v, p.v[lost]])
def thin(items, budget, weight):
	done = []
	for p, share in zip(items, fit(items, budget, weight)):
		if p.uv is None: v = reduced(p, share); n = smooth(v) if len(v) else v
		else: v, n = upright(p.v, p.n)
		if not len(v): continue
		q = Piece(v, n, p.kind, p.colour[0], p.rough, p.uv, p.image)
		done.append(q)
	return done
near = thin(pieces, NEAR, lambda p: (.4 if p.kind == CABIN else 1.0) * (.45 if size(p) < .08 else 1) * {PAINT: 2, CHROME: 1.7}.get(p.kind, 1))

# --- the lamp picture: only the parts that are used, nothing else of the download
def lamp_picture(items):
	names = list(dict.fromkeys(p.image for p in items if p.uv is not None))
	if not names: return
	W = max(pictures[n].shape[1] for n in names); H = sum(pictures[n].shape[0] for n in names)
	W, H = 512, 2 ** math.ceil(math.log2(H))
	sheet, used, y = np.zeros((H, W, 3), np.float32), np.zeros((H, W), bool), 0
	yy, xx = np.mgrid[0:H, 0:W] + .5
	for n in names:
		px = pictures[n]; h, w = px.shape[:2]
		sheet[y:y + h, :w] = px
		for p in items:
			if p.uv is None or p.image != n: continue
			p.uv = np.clip(p.uv, 0, 1) * (w, h) + (0, y)
			for a, b, c in p.uv:
				x0, y0 = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 2, 0); x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 2
				gx, gy = xx[y0:y1, x0:x1], yy[y0:y1, x0:x1]
				e = [(q[0] - p_[0]) * (gy - p_[1]) - (q[1] - p_[1]) * (gx - p_[0]) for p_, q in ((a, b), (b, c), (c, a))]
				long = max(np.linalg.norm(b - a), np.linalg.norm(c - b), np.linalg.norm(a - c)) * 2
				used[y0:y1, x0:x1] |= (np.minimum.reduce(e) > -long) | (np.maximum.reduce(e) < long)
			p.uv = p.uv / (W, H)
		y += h
	sheet[~used] = 0
	i = bpy.data.images.new("lamps", W, H, alpha=False)
	i.pixels.foreach_set(np.dstack([sheet, np.ones((H, W), np.float32)]).ravel())
	i.filepath_raw = os.path.join(out, ID + "_lamps.png"); i.file_format = "PNG"; i.save()
	print("LAMPS", ID, W, H, names)
os.makedirs(out, exist_ok=True)
lamp_picture(near)

# --- meshes
def build(name, items, material, at=(0, 0, 0)):
	v = np.concatenate([p.v for p in items]).reshape(-1, 3) - np.array(at)
	n = np.concatenate([p.n for p in items]).reshape(-1, 3)
	col = np.repeat(np.concatenate([p.colour if len(p.colour) == len(p.v) else np.repeat(p.colour[:1], len(p.v), 0) for p in items]), 3, 0)
	kind = np.repeat(np.concatenate([np.full(len(p.v), (p.kind - 20 if p.kind >= WINDOW else p.kind) + .05 + .9 * p.rough) for p in items]), 3)
	uv2 = np.concatenate([p.uv.reshape(-1, 2) if p.uv is not None else np.full((len(p.v) * 3, 2), -1.) for p in items])
	key = np.round(np.hstack([v * 1e4, n * 60, col * 255, kind[:, None] * 200, uv2 * 4096])).astype(np.int64)
	_, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
	f = inv.reshape(-1, 3); f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
	me = bpy.data.meshes.new(name); me.materials.append(mat(material))
	me.from_pydata(v[first].tolist(), [], f.tolist())
	c = me.color_attributes.new("Colour", "FLOAT_COLOR", "POINT"); c.data.foreach_set("color", np.hstack([col[first], np.ones((len(first), 1))]).ravel())
	me.uv_layers.new(name="Kind").data.foreach_set("uv", np.stack([kind[first][f], np.zeros(f.shape)], -1).ravel())
	me.uv_layers.new(name="Lamp").data.foreach_set("uv", uv2[first][f].ravel())
	me.normals_split_custom_set_from_vertices(n[first].tolist())
	o = bpy.data.objects.new(name, me); o.location = at
	bpy.context.scene.collection.objects.link(o)
	print("PART", ID, name.ljust(9), len(f))
	return o

bpy.context.view_layer.update()
WHEEL = (TYRE, RIM)
objects, wheels, afar = {}, {}, []
for c, sx, sy in (("FL", -1, 1), ("FR", 1, 1), ("RL", -1, -1), ("RR", 1, -1)):
	mine = [p for p in near if p.kind in WHEEL and np.sign(p.v.reshape(-1, 3).mean(0)[0]) == sx and np.sign(p.v.reshape(-1, 3).mean(0)[1]) == sy]
	q = np.concatenate([p.v.reshape(-1, 3) for p in mine if p.kind == TYRE])
	hub = (q.min(0) + q.max(0)) / 2
	_, axes = np.linalg.eigh(np.cov((q - hub).T)); axle = axes[:, 0] * np.sign(axes[0, 0])      # a tyre is thinnest along its axle: unless it is a pair
	if ID not in ("fuso", "bus"):
		yaw = -math.atan2(axle[1], axle[0]); r = np.array(Matrix.Rotation(yaw, 3, "Z"))
		if abs(yaw) > .05:
			print("STRAIGHT", ID, c, "%.1f degrees" % math.degrees(yaw))
			for p in mine: p.v, p.n = (p.v - hub) @ r.T + hub, p.n @ r.T
	q = np.concatenate([p.v.reshape(-1, 3) for p in mine if p.kind == TYRE]); hub = (q.min(0) + q.max(0)) / 2
	wheels["Wheel_" + c] = objects["Wheel_" + c] = build("Wheel_" + c, mine, "car", hub)
objects["Body"] = build("Body", [p for p in near if p.kind < WINDOW and p.kind not in WHEEL], "car")
objects["Glass"] = build("Glass", [p for p in near if p.kind >= WINDOW], "glass")

groups = {}
for p in near:
	if p.kind in (CABIN, COVER) or (p.uv is None and size(p) < .07): continue
	k = PANE if p.kind == WINDOW else p.kind
	colour = (.02, .022, .024) if k == PANE else p.colour[0]
	if p.uv is not None:           # the picture's middle colour
		px = pictures[p.image]; colour = linear(px.reshape(-1, 3).mean(0)) * .8
		if k == REAR: colour = RED
	groups.setdefault((k, tuple(np.round(colour, 2)), p.rough, k in WHEEL and tuple(np.sign(p.v.reshape(-1, 3).mean(0)[:2]))), []).append(p)
# hundreds of loose panels cannot be thinned one by one without falling apart: they are welded into one skin first
import bmesh
def skin(groups, weld, budget):
	kinds = [k[0] for k in groups]
	v = np.concatenate([p.v for g in groups.values() for p in g]).reshape(-1, 3)
	which = np.concatenate([np.full(sum(len(p.v) for p in g), i) for i, g in enumerate(groups.values())])
	_, first, ids = np.unique(np.round(v / .001).astype(int), axis=0, return_index=True, return_inverse=True)
	f = ids.reshape(-1, 3); good = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2]); f, which = f[good], which[good]
	_, one = np.unique(np.sort(f, axis=1), axis=0, return_index=True); f, which = f[one], which[one]
	me = bpy.data.meshes.new("skin"); me.from_pydata(v[first].tolist(), [], f.tolist())
	for i in range(len(groups)): me.materials.append(bpy.data.materials.new("g%d" % i))
	me.polygons.foreach_set("material_index", which)
	bm = bmesh.new(); bm.from_mesh(me)
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=weld)
	seen, twice = set(), []
	for f in bm.faces:
		key = frozenset(x.index for x in f.verts)
		if len(key) < 3 or key in seen: twice.append(f)
		seen.add(key)
	bmesh.ops.delete(bm, geom=twice, context="FACES")
	left, scraps = set(bm.verts), []          # loose bits too small to be seen from 60 m; lamps stay
	while left:
		patch, queue = [], [left.pop()]
		while queue:
			x = queue.pop(); patch.append(x)
			for e in x.link_edges:
				y = e.other_vert(x)
				if y in left: left.discard(y); queue.append(y)
		at = np.array([x.co for x in patch]); lamp = any(kinds[f.material_index] in (FRONT, REAR, LEFT, RIGHT) for x in patch for f in x.link_faces)
		if np.ptp(at, axis=0).max() < (.08 if lamp else .3 if ID == "prado" else .12 if ID == "bus" else .22): scraps += patch
	bmesh.ops.delete(bm, geom=scraps, context="VERTS")
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(3), use_dissolve_boundaries=False, verts=bm.verts, edges=bm.edges, delimit={"MATERIAL"})      # flat stretches first: no harm done
	bmesh.ops.triangulate(bm, faces=bm.faces)
	border = [x.index for x in bm.verts] and [i for i, x in enumerate(bm.verts) if len({f.material_index for f in x.link_faces}) > 1 or x.is_boundary]
	bm.to_mesh(me); bm.free()
	o = bpy.data.objects.new("skin", me); bpy.context.scene.collection.objects.link(o)
	hold = o.vertex_groups.new(name="free"); hold.add(list(range(len(me.vertices))), 1.0, "REPLACE"); hold.add(border, .25, "REPLACE")
	print("SKIN", ID, "flat", len(me.polygons), "of", len(which), "border", len(border), "of", len(me.vertices))
	d = o.modifiers.new("d", "DECIMATE"); d.ratio = min(1, budget / len(me.polygons)); d.vertex_group = "free"; d.vertex_group_factor = 1.0
	less = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); less.calc_loop_triangles()
	c = np.empty(len(less.vertices) * 3); less.vertices.foreach_get("co", c)
	t = np.empty(len(less.loop_triangles) * 3, int); less.loop_triangles.foreach_get("vertices", t)
	m = np.empty(len(less.loop_triangles), int); less.loop_triangles.foreach_get("material_index", m)
	bpy.data.objects.remove(o)
	return c.reshape(-1, 3)[t].reshape(-1, 3, 3), m
light = []
v, m = skin({k: g for k, g in groups.items() if k[0] not in WHEEL}, .004 if ID in ("prado", "bus") else .012, FAR - 60)
for i, k in enumerate(k for k in groups if k[0] not in WHEEL):
	mine = v[m == i]
	if len(mine): light.append(Piece(mine, smooth(mine), k[0], k[1], k[2]))
for c, w in wheels.items():          # a tyre and a disc in the rim's colour are all there is to see
	old = [p for p in near if p.kind in WHEEL and np.linalg.norm((p.v.reshape(-1, 3).min(0) + p.v.reshape(-1, 3).max(0))[1:] / 2 - np.array(w.location)[1:]) < .5 and np.sign(p.v[..., 0].mean()) == np.sign(w.location[0])]
	q = np.concatenate([p.v.reshape(-1, 3) for p in old if p.kind == TYRE]); hub = np.array(w.location); side = 1 if hub[0] > 0 else -1
	r, half = np.ptp(q[:, 2]) / 2, np.ptp(q[:, 0]) / 2
	metal = [p for p in old if p.kind == RIM]
	inner = min(max((np.ptp(p.v.reshape(-1, 3)[:, 2]) / 2 for p in metal), default=r * .62), r * .72)
	colour = np.average([p.colour.mean(0) for p in metal], axis=0, weights=[len(p.v) for p in metal]) * .72 if metal else (.3, .3, .3)
	from car_parts import box
	for points, kind, shade_, rough_ in (([(inner, half * .82), (r * .93, half), (r, half * .72), (r, -half * .85), (inner, -half * .85)], TYRE, RUBBER, .85), ([(inner, half * .82), (0, half * .45)], RIM, colour, .4)):
		rv, rn, _, _ = lathe(points, "", side, 0, 14)
		light.append(Piece(rv + hub, rn, kind, shade_, rough_))
print("FAR", ID, sum(len(p.v) for p in light))
objects["Far"] = build("Far", light, "far")

# --- shading in the corners: how much open sky each spot sees, with the road below. Looked at from 4 cm off the surface, so that the gaps
# between panels do not darken the large triangles beside them; from both sides, because some downloads have faces turned inside out
def corners(o):
	v = np.empty(len(o.data.vertices) * 3); o.data.vertices.foreach_get("co", v)
	f = np.empty(len(o.data.polygons) * 3, int); o.data.loops.foreach_get("vertex_index", f)
	return v.reshape(-1, 3) + np.array(o.location), f.reshape(-1, 3)
sky = rng.normal(size=(400, 3)); sky /= np.linalg.norm(sky, axis=1, keepdims=True); sky = sky[:(24 if DRAFT else 56)]
def shade(o, seen):
	tree = tree_of(np.concatenate([(lambda v, f: v[f])(*corners(x)) for x in seen]))
	at, f = corners(o)
	n = np.zeros_like(at); face = np.cross(at[f[:, 1]] - at[f[:, 0]], at[f[:, 2]] - at[f[:, 0]])
	for k in range(3): np.add.at(n, f[:, k], face)
	n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
	got = np.zeros(len(at))
	for side in (1, -1):
		for i in range(len(at)):
			if got[i] > .3: continue
			d = sky * np.sign(sky @ (n[i] * side))[:, None]; start = at[i] + n[i] * side * .04
			if start[2] < 0: continue
			w = d @ (n[i] * side); open_ = 0.
			here = Vector(start)
			for q, how in zip(d, w):
				if q[2] < 0 and start[2] / -q[2] < 1.2: open_ += how * .25; continue        # the road gives some light back
				if tree.ray_cast(here, Vector(q), 1.2)[0] is None: open_ += how
			got[i] = max(got[i], open_ / w.sum())
	c = np.clip(got * 1.12, 0, 1)
	lay = o.data.uv_layers["Kind"].data; uv = np.empty(len(lay) * 2); lay.foreach_get("uv", uv); uv = uv.reshape(-1, 2)
	uv[:, 1] = 1 - c[f.ravel()]           # the export turns pictures upside down
	lay.foreach_set("uv", uv.ravel())
	print("SHADE", ID, o.name.ljust(9), "darkest %.2f, middle %.2f" % (c.min(), np.median(c)))
bpy.context.view_layer.update()
for w in wheels.values(): shade(w, [w])
shade(objects["Body"], [objects["Body"], *wheels.values()]); shade(objects["Far"], [objects["Far"]])
for o in objects.values():
	o.data.color_attributes.active_color = o.data.color_attributes["Colour"]
bpy.ops.export_scene.gltf(filepath=os.path.join(out, ID + ".glb"), export_format="GLB", export_image_format="NONE", export_yup=True, export_apply=False, export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
print("DONE", ID, "near", sum(len(o.data.polygons) for n, o in objects.items() if n != "Far"), "far", len(objects["Far"].data.polygons))
