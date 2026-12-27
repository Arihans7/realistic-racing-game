class_name TerrainBuilder
extends Node3D
## The island: 256 m blocks that share three flat grids and are shaped on the graphics card from the baked height map.

const N := 2048
const CELL := 2.0
const ORIGIN := Vector2(-1500, -3400)
const BLOCK := 128          # cells
const NEAR := 230.0
const FAR := 800.0

class Ground extends StaticBody3D:
	var land: TerrainBuilder
	func surface_at(p: Vector3) -> StringName:
		return land.surface(p.x, p.z)

var material: ShaderMaterial
var _h := PackedFloat32Array()     # in units of 2 m
var _kind: Image
var _grids: Array[ArrayMesh] = []
var _blocks: Array[MeshInstance3D] = []
var _tick := 0

static func unpack(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path).decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)

## Heights and ground kinds only, enough to ask questions about the land.
func load_maps(dir: String) -> PackedByteArray:
	var raw := unpack(dir + "height.gz")
	_h = raw.to_float32_array()
	_kind = Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, unpack(dir + "ground.gz"))
	return raw

func build(dir: String, curve: Curve3D) -> void:
	var raw := load_maps(dir)
	var normal := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, unpack(dir + "normal.gz"))
	var kinds: Image = _kind.duplicate()
	kinds.generate_mipmaps()
	normal.generate_mipmaps()
	material = land_material(true)
	material.set_shader_parameter("height_tex", ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RF, raw)))
	material.set_shader_parameter("kind_tex", ImageTexture.create_from_image(kinds))
	material.set_shader_parameter("slope_tex", ImageTexture.create_from_image(normal))
	for quads in [128, 32, 8]: _grids.append(_grid(quads))
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "blocks.json"))
	var solid := {}
	for i in int(curve.get_baked_length() / 40.0):
		var p := curve.sample_baked(i * 40.0)
		for dz in [-170.0, 0.0, 170.0]:
			for dx in [-170.0, 0.0, 170.0]:
				solid[Vector2i(((Vector2(p.x + dx, p.z + dz) - ORIGIN) / (BLOCK * CELL)).floor())] = true
	for z in N / BLOCK:
		for x in N / BLOCK:
			var low: float = info.lowest[z][x]
			var high: float = info.highest[z][x]
			if high > -12.0: _block(x, z, low, high)
			if solid.has(Vector2i(x, z)): _collision(x, z)

static func land_material(displaced: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://procedural_generation/land.gdshader")
	m.set_shader_parameter("displaced", displaced)
	m.set_shader_parameter("noise_tex", Materials.noise())
	for pair in [["grass", "grass"], ["rock", "cliff"], ["sand", "sand"], ["dirt", "scrub"]]:
		for part in ["color", "normal", "arm"]:
			var path := "res://pbr_material/%s/%s_%s.jpg" % [pair[1], pair[1], part]
			m.set_shader_parameter("%s_%s" % [pair[0], part], load(path))
	return m

func _grid(quads: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	var skirt := PackedVector2Array()
	var step := BLOCK * CELL / quads
	var row := quads + 3
	for j in range(-1, quads + 2):
		for i in range(-1, quads + 2):
			var edge := i < 0 or j < 0 or i > quads or j > quads
			v.append(Vector3(clampi(i, 0, quads) * step, 0, clampi(j, 0, quads) * step))
			skirt.append(Vector2(1.0 if edge else 0.0, step))
	for j in row - 1:
		for i in row - 1:
			var k := j * row + i
			for n in [k, k + 1, k + row, k + 1, k + row + 1, k + row]: idx.append(n)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = skirt
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

func _block(x: int, z: int, low: float, high: float) -> void:
	var m := MeshInstance3D.new()
	m.position = Vector3(ORIGIN.x + x * BLOCK * CELL, 0, ORIGIN.y + z * BLOCK * CELL)
	m.mesh = _grids[2]
	m.material_override = material
	m.custom_aabb = AABB(Vector3(0, low - 8.0, 0), Vector3(BLOCK * CELL, high - low + 9.0, BLOCK * CELL))
	add_child(m)
	_blocks.append(m)

func _collision(x: int, z: int) -> void:
	var data := PackedFloat32Array()
	for j in BLOCK + 1:
		var row := mini(z * BLOCK + j, N - 1) * N
		var from := row + x * BLOCK
		data.append_array(_h.slice(from, mini(from + BLOCK + 1, row + N)))
		while data.size() < (j + 1) * (BLOCK + 1): data.append(data[data.size() - 1])
	var shape := HeightMapShape3D.new()
	shape.map_width = BLOCK + 1
	shape.map_depth = BLOCK + 1
	shape.map_data = data
	var body := Ground.new()
	body.land = self
	body.position = Vector3(ORIGIN.x + (x + 0.5) * BLOCK * CELL, 0, ORIGIN.y + (z + 0.5) * BLOCK * CELL)
	var c := CollisionShape3D.new()
	c.shape = shape
	c.scale = Vector3.ONE * CELL
	body.add_child(c)
	add_child(body)

func height(x: float, z: float) -> float:
	var fx := clampf((x - ORIGIN.x) / CELL, 0.0, N - 1.001)
	var fz := clampf((z - ORIGIN.y) / CELL, 0.0, N - 1.001)
	var i := int(fx)
	var k := int(fz) * N + i
	fx -= i
	fz -= int(fz)
	return lerpf(lerpf(_h[k], _h[k + 1], fx), lerpf(_h[k + N], _h[k + N + 1], fx), fz) * 2.0

## Metres of climb per metre.
func steepness(x: float, z: float) -> float:
	return Vector2(height(x + 1.5, z) - height(x - 1.5, z), height(x, z + 1.5) - height(x, z - 1.5)).length() / 3.0

## r: rock, g: sand, b: near the road, a: hollow
func kind(x: float, z: float) -> Color:
	return _kind.get_pixel(clampi(roundi((x - ORIGIN.x) / CELL), 0, N - 1), clampi(roundi((z - ORIGIN.y) / CELL), 0, N - 1))

func surface(x: float, z: float) -> StringName:
	var k := kind(x, z)
	if k.g > 0.45: return &"sand"
	return &"gravel" if k.r > 0.5 else &"grass"

func _process(_dt: float) -> void:
	_tick += 1
	if _tick % 8 != 1:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	for b in _blocks:
		var o := b.position
		var d := Vector2(maxf(maxf(o.x - p.x, p.x - o.x - 256.0), 0.0), maxf(maxf(o.z - p.z, p.z - o.z - 256.0), 0.0)).length()
		var want := _grids[0] if d < NEAR else (_grids[1] if d < FAR else _grids[2])
		if b.mesh != want: b.mesh = want
