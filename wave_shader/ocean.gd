class_name Ocean
extends MeshInstance3D
## The sea: a disc of rings around the camera, fine nearby and coarse at the horizon, moved by the waves below.

## direction x, z, height, length (m). Speed follows from length, as in deep water.
const WAVES: Array[Vector4] = [
	Vector4(0.94, 0.34, 0.34, 61.0), Vector4(0.76, 0.65, 0.22, 37.3), Vector4(0.995, -0.10, 0.16, 23.1), Vector4(0.55, 0.835, 0.10, 14.7),
	Vector4(0.90, -0.436, 0.075, 10.3), Vector4(0.42, 0.907, 0.05, 7.1), Vector4(0.97, 0.243, 0.035, 4.7), Vector4(0.70, -0.714, 0.02, 3.1)]

var time := 0.0
var swell := 1.0:
	set(to):
		swell = to
		_mat.set_shader_parameter("swell", to)
var _mat := ShaderMaterial.new()

## swell: 1 in a light breeze, more in bad weather.
static func height(at: Vector2, when: float, swell := 1.0) -> float:
	var h := 0.0
	for w in WAVES:
		var k := TAU / w.w
		h += w.z * sin(k * (at.x * w.x + at.y * w.y) - sqrt(9.81 * k) * when)
	return h * swell

func setup(land: ShaderMaterial) -> void:
	_mat.shader = load("res://wave_shader/ocean.gdshader")
	_mat.set_shader_parameter("waves", WAVES)
	_mat.set_shader_parameter("height_tex", land.get_shader_parameter("height_tex"))
	_mat.set_shader_parameter("noise_tex", Materials.noise())
	_mat.set_shader_parameter("ripple_tex", _ripples())
	mesh = _rings()
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-9000, -3, -9000), Vector3(18000, 6, 18000))
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func _ripples() -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.014
	n.fractal_octaves = 5
	n.fractal_gain = 0.55
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = 5.0
	t.generate_mipmaps = true
	t.noise = n
	return t

func _rings() -> ArrayMesh:
	const AROUND := 160
	var v := PackedVector3Array([Vector3.ZERO])
	var gap := PackedVector2Array([Vector2(0.5, 0)])
	var idx := PackedInt32Array()
	var r := 0.8
	var rings := 0
	while r < 9000.0:
		for i in AROUND:
			v.append(Vector3(cos(i * TAU / AROUND), 0, sin(i * TAU / AROUND)) * r)
			gap.append(Vector2(r * TAU / AROUND, 0))
		r *= 1.042 if r < 1500.0 else 1.12
		rings += 1
	for i in AROUND: idx.append_array([0, 1 + i, 1 + (i + 1) % AROUND])
	for j in rings - 1:
		for i in AROUND:
			var a := 1 + j * AROUND + i
			var b := 1 + j * AROUND + (i + 1) % AROUND
			idx.append_array([a, a + AROUND, b, b, a + AROUND, b + AROUND])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = gap
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

func _process(dt: float) -> void:
	time += dt
	_mat.set_shader_parameter("time", time)
	var cam := get_viewport().get_camera_3d()
	if cam: global_position = Vector3(cam.global_position.x, 0, cam.global_position.z)
