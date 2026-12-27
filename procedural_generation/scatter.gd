class_name Scatter
extends Node3D
## Rocks and plants, always in the same places. plan() decides where, build() draws them in shared batches.

## count: tries. band: metres from the road's middle. size: smallest and largest scale. reach: drawn up to here. wide: radius at scale 1.
const KINDS := {
	&"grass_dry": {"model": "grass_medium_01", "count": 42000, "band": Vector2(10.6, 40), "size": Vector2(0.8, 1.4), "reach": 80.0, "wide": 1.2, "plant": true, "tree": false, "sway": 0.10, "clump": 0.0},
	&"grass_tuft": {"model": "grass_medium_02", "count": 30000, "band": Vector2(10.6, 48), "size": Vector2(0.8, 1.4), "reach": 85.0, "wide": 1.2, "plant": true, "tree": false, "sway": 0.08, "clump": 0.0},
	&"heath": {"model": "wild_rooibos_bush", "count": 9000, "band": Vector2(10.5, 95), "size": Vector2(1.0, 2.2), "reach": 150.0, "wide": 0.42, "plant": true, "tree": false, "sway": 0.03, "clump": 0.35},
	&"shrub": {"model": "shrub_02", "count": 7500, "band": Vector2(12, 200), "size": Vector2(0.6, 1.25), "reach": 330.0, "wide": 0.9, "plant": true, "tree": false, "sway": 0.03, "clump": 0.45},
	&"bush": {"model": "searsia_lucida", "count": 3600, "band": Vector2(13, 260), "size": Vector2(0.8, 1.7), "reach": 420.0, "wide": 1.0, "plant": true, "tree": false, "sway": 0.04, "clump": 0.55},
	&"tree_a": {"model": "island_tree_01", "count": 1500, "band": Vector2(17, 620), "size": Vector2(0.9, 1.7), "reach": 130.0, "wide": 2.5, "plant": true, "tree": true, "sway": 0.05, "clump": 0.60},
	&"tree_b": {"model": "island_tree_02", "count": 1300, "band": Vector2(16, 560), "size": Vector2(0.9, 1.6), "reach": 130.0, "wide": 2.2, "plant": true, "tree": true, "sway": 0.05, "clump": 0.60},
	&"boulder_a": {"model": "namaqualand_boulder_02", "tint": Color(0.78, 0.92, 1.08), "count": 700, "band": Vector2(12, 240), "size": Vector2(0.4, 2.0), "reach": 480.0, "wide": 1.3, "plant": false, "tree": false, "sway": 0.0, "clump": 0.4},
	&"boulder_b": {"model": "namaqualand_boulder_03", "tint": Color(0.70, 0.86, 1.08), "count": 600, "band": Vector2(13, 240), "size": Vector2(0.4, 1.8), "reach": 520.0, "wide": 1.6, "plant": false, "tree": false, "sway": 0.0, "clump": 0.4},
	&"boulder_c": {"model": "namaqualand_boulder_04", "tint": Color(0.62, 0.86, 1.15), "count": 600, "band": Vector2(13, 240), "size": Vector2(0.4, 1.9), "reach": 520.0, "wide": 1.4, "plant": false, "tree": false, "sway": 0.0, "clump": 0.4},
}
const CELL := 64.0
const LAYER := 4     # visual layer of its own, so that reflections can leave the plants out
const LEAF_MATERIALS := ["leaf", "leaves", "twigs", "shrub", "grass"]

var spots := {}
var leaves: Array[ShaderMaterial] = []
var _road := {}     # road points by 16 m square

func plan(layout: CoastLayout, land: TerrainBuilder) -> void:
	var full := layout.length()
	for i in int(full / 4.0):
		var p := layout.curve.sample_baked(i * 4.0)
		var c := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
		if not _road.has(c): _road[c] = PackedVector2Array()
		_road[c].append(Vector2(p.x, p.z))
	var groves := FastNoiseLite.new()
	groves.seed = CoastLayout.SEED
	groves.frequency = 0.011
	var rng := RandomNumberGenerator.new()
	for id: StringName in KINDS:
		var k: Dictionary = KINDS[id]
		rng.seed = hash(String(id)) + CoastLayout.SEED
		var out: Array[Transform3D] = []
		for i in k.count:
			var d := rng.randf() * full
			var away: float = lerpf(k.band.x, k.band.y, pow(rng.randf(), 1.5)) * (1.0 if rng.randf() < 0.5 else -1.0)
			var size: float = lerpf(k.size.x, k.size.y, pow(rng.randf(), 1.6))
			var yaw := rng.randf() * TAU
			var chance := rng.randf()
			var at := layout.curve.sample_baked(d)
			var to := layout.curve.sample_baked(fposmod(d + 1.0, full)) - at
			var side := Vector2(-to.z, to.x).normalized() * away
			var x := at.x + side.x
			var z := at.z + side.y
			if CoastLayout.within(d, CoastLayout.TUNNEL + Vector2(-8, 8)) and absf(away) < 40.0: continue
			var kind := land.kind(x, z)
			var y := land.height(x, z)
			if k.plant and (y < 1.6 or kind.g > 0.35 or kind.r > 0.45): continue
			if not k.plant and y < -1.5: continue
			if k.clump > 0.0 and groves.get_noise_2d(x + 900.0 * k.wide, z) * 0.5 + 0.5 < k.clump * (0.65 + 0.5 * chance): continue
			var steep := land.steepness(x, z)
			if steep > (0.7 if k.tree else 1.1): continue
			if kind.b > 0.0 and _road_distance(Vector2(x, z)) < CoastLayout.HALF_WIDTH + 2.4 + k.wide * size: continue
			var basis := Basis(Vector3.UP, yaw)
			if k.reach < 100.0:   # grass patches lie along the slope
				var up := Vector3(land.height(x - 1.0, z) - land.height(x + 1.0, z), 2.0, land.height(x, z - 1.0) - land.height(x, z + 1.0)).normalized()
				basis = Basis(Quaternion(Vector3.UP, up)) * basis
				steep = 0.0
			if not k.plant: basis = Basis(Vector3(cos(yaw), 0, sin(yaw)), rng.randf_range(-0.25, 0.25)) * basis
			var sunk := 0.03 * size if k.plant else 0.18 * size
			out.append(Transform3D(basis.scaled(Vector3.ONE * size), Vector3(x, y - sunk - steep * k.wide * size * 0.25, z)))
		spots[id] = out

func _road_distance(p: Vector2) -> float:
	var c := Vector2i(floori(p.x / 16.0), floori(p.y / 16.0))
	var best := 1e9
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			for q: Vector2 in _road.get(c + Vector2i(dx, dy), PackedVector2Array()): best = minf(best, p.distance_squared_to(q))
	return sqrt(best)

func build() -> void:
	_add_solids()
	for id: StringName in spots:
		var k: Dictionary = KINDS[id]
		var shapes := meshes(k.model, k)
		var cells := FrustumCulling.cells(spots[id], CELL, shapes.size())
		for c: Vector3i in cells: _batch(shapes[c.z], cells[c], k.reach, k.reach > 160.0)   # small plants cast no shadows: they cost more than they show
		if k.tree:
			var far := FrustumCulling.cells(spots[id], 256.0)
			for c in far: _imposters(k, far[c])

## What a car can hit: [transform without scale, radius, height, is a rock] for rocks and trunks within 60 m of the road.
func solids() -> Array:
	var out := []
	for id: StringName in KINDS:
		var k: Dictionary = KINDS[id]
		if k.plant and not k.tree: continue
		for x: Transform3D in spots[id]:
			if _road_distance(Vector2(x.origin.x, x.origin.z)) >= 62.0: continue
			out.append([id, x])
	return out

func _add_solids() -> void:
	var hulls := {}
	var cells := {}
	for s in solids():
		var k: Dictionary = KINDS[s[0]]
		var x: Transform3D = s[1]
		var size := x.basis.get_scale().x
		var c := CollisionShape3D.new()
		c.transform = Transform3D(x.basis.orthonormalized(), x.origin)
		if k.tree:
			var trunk := CylinderShape3D.new()
			trunk.radius = 0.28 * size
			trunk.height = 2.0 * size
			c.shape = trunk
			c.position.y += size
		else:
			if not hulls.has(s[0]): hulls[s[0]] = meshes(k.model, k)[0].create_convex_shape(true, true).points
			var hull := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for p: Vector3 in hulls[s[0]]: points.append(p * size)
			hull.points = points
			c.shape = hull
		var cell := Vector2i(floori(x.origin.x / 256.0), floori(x.origin.z / 256.0))
		if not cells.has(cell):
			cells[cell] = StaticBody3D.new()
			cells[cell].set_meta(&"surface", &"gravel")
			add_child(cells[cell])
		cells[cell].add_child(c)

func _batch(mesh: Mesh, at: Array[Transform3D], reach: float, shadows: bool) -> void:
	var mid := at[0].origin
	var local: Array[Transform3D] = []
	for x in at: local.append(Transform3D(x.basis, x.origin - mid))
	var m := DrawCallBatching.many(mesh, local)
	m.position = mid
	m.layers = LAYER
	m.visibility_range_end = reach + CELL
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)

func _imposters(k: Dictionary, at: Array[Transform3D]) -> void:
	var path := "res://billboard_imposters/%s" % k.model
	if not ResourceLoader.exists(path + "_color.png"):
		return
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://billboard_imposters/imposter.gdshader")
	mat.set_shader_parameter("color_tex", load(path + "_color.png"))
	mat.set_shader_parameter("normal_tex", load(path + "_normal.png"))
	mat.set_shader_parameter("size", info.size)
	mat.set_shader_parameter("begin", k.reach)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * info.size
	quad.center_offset = Vector3(0, info.middle, 0)
	quad.material = mat
	leaves.append(mat)
	_batch(quad, at, 3500.0, false)
	(get_child(get_child_count() - 1) as MultiMeshInstance3D).add_to_group(&"imposters")

## part: names a second look of the same model, with its own materials.
static func meshes(model: String, k: Dictionary, part := "") -> Array[Mesh]:
	var out: Array[Mesh] = []
	var scene: Node = load("res://assets/models/%s/%s.glb" % [model, model]).instantiate()
	for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var shared: Mesh
		for i in m.mesh.get_surface_count():
			var name: String = m.mesh.surface_get_material(i).resource_name if m.mesh.surface_get_material(i) else model
			if part and not shared: shared = m.mesh.duplicate()
			(shared if part else m.mesh).surface_set_material(i, material(model, name + part, k))
		out.append(shared if part else m.mesh)
	scene.free()
	return out

static var _made := {}
static func material(model: String, part: String, k: Dictionary) -> Material:
	var key := model + "|" + part
	if _made.has(key): return _made[key]
	var dir := "res://assets/models/%s/" % model
	var leafy: bool = k.plant and FileAccess.file_exists(dir + model + "_leaf.png.import") and (LEAF_MATERIALS.any(func(w): return part.contains(w)) or not k.tree)
	if k.tree and not part.contains("leaves"): leafy = false
	var mat: Material
	if leafy:
		var s := ShaderMaterial.new()
		s.shader = load("res://subsurface_scattering/foliage.gdshader")
		s.set_shader_parameter("color_tex", load(dir + model + "_leaf.png"))
		s.set_shader_parameter("normal_tex", load(dir + model + ("_leaves" if k.tree else "") + "_nor_gl_2k.jpg"))
		s.set_shader_parameter("sway", k.sway)
		s.set_shader_parameter("reach", k.reach)
		mat = s
	else:
		var base := dir + model + ("_branches" if part.contains("branches") else "")
		var m := StandardMaterial3D.new()
		m.albedo_color = k.get("tint", Color.WHITE)
		m.albedo_texture = load(base + "_diff_2k.jpg")
		m.normal_enabled = true
		m.normal_texture = load(base + "_nor_gl_2k.jpg")
		m.roughness_texture = load(base + "_arm_2k.jpg")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.ao_enabled = true
		m.ao_texture = load(base + "_arm_2k.jpg")
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if k.reach < 1000.0:
			m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_OBJECT_DITHER
			m.distance_fade_max_distance = k.reach * 0.88
			m.distance_fade_min_distance = k.reach
		mat = Materials.weathered(m)
	_made[key] = mat
	return mat

func set_glow(on: bool) -> void:
	for key in _made:
		if _made[key] is ShaderMaterial: _made[key].set_shader_parameter("glow", 1.0 if on else 0.0)
