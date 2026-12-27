class_name RoadBuilder
extends Node3D
## Tarmac, verges, kerbs, guard rail and tunnel, laid along the lap in 100 m pieces of mesh joined at shared points.

const STEP := 2.5
const PER_CHUNK := 40       # stations per chunk: 100 m
const RAMP := 10.0          # the tunnel walkway rises over this length, so it has no lip to hit
const RAIL := Vector2(640, 2700)
const ARCH: Array[Vector2] = [Vector2(-7.7, -0.6), Vector2(-7.7, 3.0), Vector2(-7.0, 4.5), Vector2(-5.4, 5.8), Vector2(-3.0, 6.6), Vector2(0, 6.9), Vector2(3.0, 6.6), Vector2(5.4, 5.8), Vector2(7.0, 4.5), Vector2(7.7, 3.0), Vector2(7.7, -0.6)]
const BEAM: Array[Vector2] = [Vector2(0.0, 0.42), Vector2(0.07, 0.47), Vector2(0.07, 0.53), Vector2(0.0, 0.58), Vector2(0.07, 0.63), Vector2(0.07, 0.69), Vector2(0.0, 0.74)]

var track: Track
var layout: CoastLayout
var lamps: Array[OmniLight3D] = []
var lamp_material := StandardMaterial3D.new()
var _asphalt: ShaderMaterial
var _concrete: Array[ShaderMaterial] = []
var _lamp_points: Array[Vector3] = []
var _at: Array[Transform3D] = []
var _along := PackedFloat32Array()
var _bend := PackedFloat32Array()
var _whole := {}              # solids that run through all pieces: name -> triangles
var _bore := Vector2.ZERO     # first and last station inside the tunnel, metres round the lap

func build(t: Track, plan: CoastLayout, dir: String) -> void:
	track = t
	layout = plan
	var full := t.length()
	var n := int(full / STEP / PER_CHUNK) * PER_CHUNK
	for i in n + 1:
		var d := full * i / n
		_along.append(d)
		_at.append(t.road_transform(d) if i < n else _at[0])
		_bend.append(layout.bend(d, 12.0))
	for i in n + 1:
		if _in_tunnel(i):
			if _bore.x == 0.0: _bore.x = _along[i]
			_bore.y = _along[i]
	var asphalt := Materials.surface("asphalt", "road", {"half_width": 6.0})
	_asphalt = asphalt
	for i in range(0, _at.size(), 5):
		if _in_tunnel(i):
			for x in [-3.6, 3.6]: _lamp_points.append(_point(i, Vector2(x, 6.2)))
	var walkway := _baked_concrete("concrete")
	var gravel := Materials.surface("gravel", "ground", {"tile": 2.2})
	var sand := Materials.surface("sand", "ground", {"tile": 2.6})
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.56, 0.57, 0.58)
	steel.metallic = 0.85
	steel.roughness = 0.42
	steel.cull_mode = BaseMaterial3D.CULL_DISABLED
	var kerb := ShaderMaterial.new()
	kerb.shader = load("res://procedural_generation/kerb.gdshader")
	kerb.set_shader_parameter("noise_tex", Materials.noise())
	for c in n / PER_CHUNK:
		var a := c * PER_CHUNK
		_strip(a, [Vector2(-6, 0), Vector2(0, 0), Vector2(6, 0)], asphalt, &"tarmac", func(_i): return true)
		var mid := _along[a + PER_CHUNK / 2]
		var shore := mid < CoastLayout.BEACH.y
		for s in [-1.0, 1.0]:
			var profile := [Vector2(6, 0), Vector2(7.2, -0.06), Vector2(9.2, -0.52)]
			if s < 0: profile = [Vector2(-9.2, -0.52), Vector2(-7.2, -0.06), Vector2(-6, 0)]
			_strip(a, profile, sand if shore and s < 0 else gravel, &"sand" if shore and s < 0 else &"gravel", func(i): return not _deep(i))
			var walk := [Vector2(6, 0), Vector2(6.04, 0.16), Vector2(7.2, 0.174), Vector2(7.7, 0.18)]
			if s < 0: walk = [Vector2(-7.7, 0.18), Vector2(-7.2, 0.174), Vector2(-6.04, 0.16), Vector2(-6, 0)]
			_strip(a, walk, walkway, &"tarmac", _in_tunnel, true, _walk_height, "walkway %d" % s)
			var k := [Vector2(5.55, 0.004), Vector2(5.95, 0.035), Vector2(6.6, 0.03), Vector2(6.75, -0.08)]
			if s < 0: k = [Vector2(-6.75, -0.08), Vector2(-6.6, 0.03), Vector2(-5.95, 0.035), Vector2(-5.55, 0.004)]
			_strip(a, k, kerb, &"tarmac", func(i): return _bend[i] * s > 1.0 / 170.0 and not _in_tunnel(i))
		_rail(a, steel)
	_tunnel(dir)
	for faces: PackedVector3Array in _whole.values():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		_solid_body(shape, &"tarmac")
	_whole.clear()

func _in_tunnel(i: int) -> bool:
	return CoastLayout.within(_along[i], CoastLayout.TUNNEL)

## In the tunnel with both neighbours: the verge runs on to the first and last tunnel station, so nothing is missing there.
func _deep(i: int) -> bool:
	return _in_tunnel(maxi(i - 1, 0)) and _in_tunnel(i) and _in_tunnel(mini(i + 1, _at.size() - 1))

## The walkway leaves the verge's height at the opening and rises to its own.
func _walk_height(i: int, p: Vector2) -> float:
	var far := absf(p.x)
	var verge := lerpf(0.0, -0.06, (far - 6.0) / 1.2) if far < 7.2 else lerpf(-0.06, -0.52, (far - 7.2) / 2.0)
	var mouth := minf(_along[i] - _bore.x, _bore.y - _along[i])
	return lerpf(verge, p.y, smoothstep(0.0, RAMP, mouth))

func _point(i: int, p: Vector2) -> Vector3:
	return _at[i] * Vector3(p.x, p.y, 0)

## A ribbon with the given cross-section (left to right), for the stations where wanted.call(i) is true.
## height.call(i, point), if given, moves the points up or down along the way.
## whole: cars scrape along this one, so all its pieces become one solid of that name. At a joint of two solids a car would catch and spin.
func _strip(a: int, profile: Array, material: Material, surface: StringName, wanted: Callable, solid := true, height := Callable(), whole := "") -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across := PackedFloat32Array([0.0])
	for k in range(1, profile.size()): across.append(across[k - 1] + profile[k].distance_to(profile[k - 1]))
	var count := 0
	for i in range(a, a + PER_CHUNK):
		if not (wanted.call(i) and wanted.call(i + 1)): continue
		for k in profile.size() - 1:
			var slope: Vector2 = profile[k + 1] - profile[k]
			for corner in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
				var j: int = i + corner[0]
				var p: Vector2 = profile[k + corner[1]]
				if height: p.y = height.call(j, p)
				var side := p.x if p.x != 0.0 or profile.size() == 3 else across[k + corner[1]]
				var normal := (_at[j].basis * Vector3(-slope.y, slope.x, 0)).normalized()
				st.set_normal(normal)
				st.set_color(_marks(j, p.x) if material == _asphalt and not _in_tunnel(j) else _light(j, _point(j, p), normal))
				st.set_uv(Vector2(side, _along[j]) / 4.0)
				st.set_uv2(Vector2(side, _along[j]))
				st.add_vertex(_point(j, p))
		count += 1
	if count == 0:
		return
	st.index()
	st.generate_tangents()
	var mesh := st.commit()
	_place(mesh, material, surface, solid and whole == "")
	if whole != "":
		var faces: PackedVector3Array = _whole.get(whole, PackedVector3Array())
		faces.append_array(mesh.get_faces())
		_whole[whole] = faces

## What the tarmac shader draws outside the tunnel. Red falls where cars brake, green falls where sand blows on.
func _marks(i: int, x: float) -> Color:
	var sand := (1.0 - smoothstep(CoastLayout.BEACH.y - 120.0, CoastLayout.BEACH.y, _along[i])) * (1.0 if x < 0.0 else 0.35 if x > 0.0 else 0.15)
	return Color(1.0 - layout.braking(_along[i]), 1.0 - sand, 1.0, 1.0)

## Baked light for tunnel stations; opaque white means "lit normally".
func _light(i: int, at: Vector3, normal: Vector3) -> Color:
	if not _in_tunnel(i):
		return Color.WHITE
	var mouth := minf(_along[i] - CoastLayout.TUNNEL.x, CoastLayout.TUNNEL.y - _along[i])
	var c := TunnelBake.light(at, normal, _near_lamps(i), Color(1.0, 0.84, 0.64), mouth) / 6.0
	return Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0), 0.0)

var _lamp_cache := {}
func _near_lamps(i: int) -> Array[Vector3]:
	if not _lamp_cache.has(i):
		var out: Array[Vector3] = []
		for l in _lamp_points:
			if l.distance_squared_to(_at[i].origin) < 1600.0: out.append(l)
		_lamp_cache[i] = out
	return _lamp_cache[i]

func _baked_concrete(set_name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://light_baking/tunnel.gdshader")
	for part in ["color", "normal", "arm"]: m.set_shader_parameter(part + "_tex", load("res://pbr_material/%s/%s_%s.jpg" % [set_name, set_name, part]))
	m.set_shader_parameter("noise_tex", Materials.noise())
	_concrete.append(m)
	return m

func set_baked(on: bool) -> void:
	for m in _concrete + [_asphalt]: m.set_shader_parameter("baked", 1.0 if on else 0.0)

func _place(mesh: ArrayMesh, material: Material, surface: StringName, solid: bool, shadows := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	if solid: _solid_body(mesh.create_trimesh_shape(), surface)
	return m

func _solid_body(shape: ConcavePolygonShape3D, surface: StringName) -> void:
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.set_meta(&"surface", surface)
	var c := CollisionShape3D.new()
	c.shape = shape
	body.add_child(c)
	add_child(body)

func _rail(a: int, steel: Material) -> void:
	var here := func(i): return CoastLayout.within(_along[i], RAIL) and not _in_tunnel(i)
	var profile := []
	for b in BEAM: profile.append(Vector2(-7.55 + b.x, b.y))
	var before := get_child_count()
	_strip(a, profile, steel, &"tarmac", here, false)
	if get_child_count() == before:
		return
	(get_child(before) as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"tarmac")
	add_child(body)
	var post := BoxMesh.new()
	post.size = Vector3(0.11, 1.25, 0.14)
	var spots: Array[Transform3D] = []
	for i in range(a, a + PER_CHUNK, 2):
		if not (here.call(i) and here.call(i + 2)): continue
		spots.append(_at[i] * Transform3D(Basis.IDENTITY, Vector3(-7.66, 0.12, 0)))
		var p := _point(i, Vector2(-7.7, 0.5))
		var q := _point(i + 2, Vector2(-7.7, 0.5))
		var box := BoxShape3D.new()
		box.size = Vector3(0.35, 1.0, p.distance_to(q) + 0.1)
		var c := CollisionShape3D.new()
		c.shape = box
		c.transform = Transform3D(Basis.looking_at(q - p, _at[i].basis.y), (p + q) * 0.5)
		body.add_child(c)
	add_child(DrawCallBatching.many(post, spots, steel))

func _tunnel(dir: String) -> void:
	var wall := Materials.triplanar("wall")
	var first := -1
	var last := 0
	for i in _at.size():
		if _in_tunnel(i):
			if first < 0: first = i
			last = i
	# lining, seen from inside
	var lining := _baked_concrete("wall")
	var inside := ARCH.duplicate()
	inside.reverse()
	for a in range(first / PER_CHUNK, last / PER_CHUNK + 1): _strip(a * PER_CHUNK, inside, lining, &"tarmac", _in_tunnel, true, Callable(), "lining")
	# walls and roof hide everything outside from cameras in the tunnel, and the tunnel from outside
	var hide := PackedVector3Array()
	var order := PackedInt32Array()
	for i in range(first, last + 1, 4):
		for p in ARCH: hide.append(_point(i, p * 1.04 + Vector2(0, 0.1)))
	for r in hide.size() / ARCH.size() - 1:
		for k in ARCH.size() - 1:
			var j := r * ARCH.size() + k
			var w := ARCH.size()
			order.append_array([j, j + 1, j + w, j + 1, j + w + 1, j + w, j + w, j + 1, j, j + w, j + w + 1, j + 1])
	# the same shell, seen only by the sun: walls and hill are one-sided and would let light through
	var faces := SurfaceTool.new()
	faces.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in hide: faces.add_vertex(v)
	for k in order: faces.add_index(k)
	var night := MeshInstance3D.new()
	night.mesh = faces.commit()
	night.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(night)
	add_child(OcclusionCulling.solid(hide, order))
	# hill over the top
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "blocks.json"))
	var rows := int(info.roof[0])
	var cols := int(info.roof[1])
	var h := TerrainBuilder.unpack(dir + "roof.gz").to_float32_array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := int(CoastLayout.TUNNEL.x) - 6
	for r in rows:
		var d := clampf(start + r * 2.0, _along[first], _along[last])   # flush with the portals
		var road := track.road_transform(d)
		var right := (road.basis.x * Vector3(1, 0, 1)).normalized()
		for k in cols:
			var p := road.origin + right * (-18.0 + k * 2.0)
			p.y = h[r * cols + k]
			st.add_vertex(p)
	for r in rows - 1:
		for k in cols - 1:
			var i := r * cols + k
			for v in [i, i + cols, i + 1, i + 1, i + cols, i + cols + 1]: st.add_index(v)
	st.generate_normals()
	_place(st.commit(), TerrainBuilder.land_material(false), &"grass", true, true)
	for end in [[first, 1.0, 3], [last, -1.0, rows - 4]]: _portal(end[0], end[1], h.slice(end[2] * cols, end[2] * cols + cols), wall)
	# lamps
	lamp_material.albedo_color = Color(1.0, 0.86, 0.62)
	lamp_material.emission_enabled = true
	lamp_material.emission = Color(1.0, 0.80, 0.52)
	lamp_material.emission_energy_multiplier = 9.0
	var tube := BoxMesh.new()
	tube.size = Vector3(0.28, 0.09, 1.7)
	var spots: Array[Transform3D] = []
	for i in range(first + (5 - first % 5) % 5, last, 5):   # the same places the baked light was worked out for
		for x in [-3.6, 3.6]: spots.append(_at[i] * Transform3D(Basis(Vector3.BACK, -signf(x) * 0.42), Vector3(x, 6.28, 0)))
		if i % 10 == 0:
			var l := OmniLight3D.new()
			l.position = _point(i, Vector2(0, 5.6))
			l.omni_range = 21.0
			l.omni_attenuation = 1.1
			l.light_energy = 3.2
			l.light_specular = 0.05
			l.light_color = Color(1.0, 0.80, 0.54)
			l.light_size = 0.5
			l.distance_fade_enabled = true
			l.distance_fade_begin = 170.0
			l.distance_fade_length = 40.0
			l.light_cull_mask = 2   # cars only: walls and road have this light baked in
			add_child(l)
			lamps.append(l)
	add_child(DrawCallBatching.many(tube, spots, lamp_material))
	# what cars mirror inside the tunnel, photographed once
	for i in range(first + 12, last - 11, 17):     # their boxes are 52 m long and must not stick out of the openings
		var probe := ReflectionProbe.new()
		probe.interior = true
		probe.reflection_mask = 0xFFFFF & ~2   # detailed cars carry their own reflection
		probe.box_projection = true
		probe.size = Vector3(17.0, 9.0, 52.0)
		probe.origin_offset = Vector3(0, -1.5, 0)
		probe.max_distance = 90.0
		probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		probe.ambient_color = Color(1.0, 0.80, 0.55)
		probe.ambient_color_energy = 0.35
		add_child(probe)
		probe.transform = _at[i] * Transform3D(Basis.IDENTITY, Vector3(0, 3.6, 0))

## Concrete front with the arch cut out, up to the hill line.
func _portal(i: int, facing: float, hill: PackedFloat32Array, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var road := _at[i]
	var top := func(x: float) -> float:
		var f := clampf((x + 18.0) / 2.0, 0.0, hill.size() - 1.001)
		return maxf(lerpf(hill[int(f)], hill[int(f) + 1], f - int(f)) - road.origin.y + 0.5, 7.8)
	var outer: Array[Vector2] = [Vector2(-17.5, -1.5)]
	for k in range(1, ARCH.size() - 1):
		var x := lerpf(-17.5, 17.5, (k - 1) / float(ARCH.size() - 3))
		outer.append(Vector2(x, top.call(x)))
	outer.append(Vector2(17.5, -1.5))
	for depth in [0.0, 1.0]:    # front face, then the thickness of the parapet
		for k in ARCH.size() - 1:
			var quad: Array
			if depth == 0.0:
				quad = [_solid(ARCH[k], 0.7), _solid(outer[k], 0.7), _solid(ARCH[k + 1], 0.7), _solid(outer[k + 1], 0.7)]
			else:
				quad = [_solid(outer[k], 0.7), _solid(outer[k], -0.4), _solid(outer[k + 1], 0.7), _solid(outer[k + 1], -0.4)]
			var ids := [0, 1, 2, 2, 1, 3] if facing < 0.0 else [0, 2, 1, 1, 2, 3]
			for v in ids: st.add_vertex(road * (quad[v] * Vector3(1, 1, facing)))
		for k in ARCH.size() - 1:
			if depth == 0.0: continue
			var quad := [_solid(ARCH[k], -0.4), _solid(ARCH[k], 0.7), _solid(ARCH[k + 1], -0.4), _solid(ARCH[k + 1], 0.7)]
			var ids := [0, 1, 2, 2, 1, 3] if facing < 0.0 else [0, 2, 1, 1, 2, 3]
			for v in ids: st.add_vertex(road * (quad[v] * Vector3(1, 1, facing)))
	st.generate_normals()
	var two_sided: StandardMaterial3D = material.duplicate()
	two_sided.cull_mode = BaseMaterial3D.CULL_DISABLED
	_place(st.commit(), two_sided, &"tarmac", true, true)

static func _solid(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x, p.y, z)
