class_name Materials
extends RefCounted
## Loads scanned materials and shares them, so identical surfaces are drawn together.

static var _cache := {}
static var _noise: NoiseTexture2D
static var _soak := {}      # plain materials that get wet and dusty: their own colour

static func noise() -> NoiseTexture2D:
	if _noise == null:
		_noise = NoiseTexture2D.new()
		_noise.width = 512
		_noise.height = 512
		_noise.seamless = true
		_noise.generate_mipmaps = true
		var n := FastNoiseLite.new()
		n.frequency = 0.012
		n.fractal_octaves = 5
		_noise.noise = n
	return _noise

static func surface(set_name: String, shader: String, params := {}) -> ShaderMaterial:
	var key := "%s|%s|%s" % [set_name, shader, params]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://pbr_material/%s.gdshader" % shader)
		for part in ["color", "normal", "arm"]:
			m.set_shader_parameter(part + "_tex", load("res://pbr_material/%s/%s_%s.jpg" % [set_name, set_name, part]))
		m.set_shader_parameter("noise_tex", noise())
		for p in params: m.set_shader_parameter(p, params[p])
		_cache[key] = m
	return _cache[key]

## Plain materials cannot read the weather themselves, so they are told.
static func weathered(m: StandardMaterial3D) -> StandardMaterial3D:
	_soak[m] = m.albedo_color
	return m

static func weather(wet: float, dust: float) -> void:
	for m: StandardMaterial3D in _soak:
		var c: Color = _soak[m]
		m.albedo_color = c.lerp(Color(c.r * 1.05, c.g * 0.88, c.b * 0.66), dust) * Color(1, 1, 1).lerp(Color(0.58, 0.60, 0.62), wet)
		m.roughness = lerpf(1.0, 0.5, wet)

## Lays the mirror over every road, or takes it away. Lanes that are always wet keep it as long as the player wants reflections.
static func reflect(wet: bool, wanted: bool) -> void:
	for key: String in _cache:
		if not key.contains("|road|"): continue
		var m: ShaderMaterial = _cache[key]
		var always: Variant = m.get_shader_parameter("wetness")
		if not wanted or not (wet or (always != null and always > 0.0)):
			m.next_pass = null
		elif m.next_pass == null:
			var over := ShaderMaterial.new()
			over.shader = load("res://weather/wet_road.gdshader")
			over.set_shader_parameter("noise_tex", noise())
			if always != null: over.set_shader_parameter("wetness", always)
			m.next_pass = over

## For walls and other upright things: the scan is projected from three sides, so no texture layout is needed.
static func triplanar(set_name: String, metres := 3.0) -> StandardMaterial3D:
	var key := "tri|%s|%s" % [set_name, metres]
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		var dir := "res://pbr_material/%s/%s_" % [set_name, set_name]
		m.albedo_texture = load(dir + "color.jpg")
		m.normal_enabled = true
		m.normal_texture = load(dir + "normal.jpg")
		m.roughness_texture = load(dir + "arm.jpg")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / metres
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_cache[key] = m
	return _cache[key]
