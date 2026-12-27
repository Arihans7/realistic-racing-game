class_name ScreenPass
extends CompositorEffect
## Base for effects drawn over the finished picture with compute shaders.

var rd: RenderingDevice
var _pipes := {}
var _shaders := {}
var _linear: RID
var _nearest: RID

func _init() -> void:
	RenderingServer.call_on_render_thread(_setup)

func shader_paths() -> Array[String]:
	return []

func _setup() -> void:
	rd = RenderingServer.get_rendering_device()
	if rd == null:
		return   # headless
	for path in shader_paths():
		var spirv: RDShaderSPIRV = load(path).get_spirv()
		if spirv.compile_error_compute != "":
			push_error(path + ": " + spirv.compile_error_compute)
			continue
		_shaders[path] = rd.shader_create_from_spirv(spirv)
		_pipes[path] = rd.compute_pipeline_create(_shaders[path])
	var s := RDSamplerState.new()
	s.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	s.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_linear = rd.sampler_create(s)
	_nearest = rd.sampler_create(RDSamplerState.new())

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and rd:
		for path in _shaders: rd.free_rid(_shaders[path])
		rd.free_rid(_linear)
		rd.free_rid(_nearest)

func _uniform(binding: int, tex: RID, sampled: bool, linear := false) -> RDUniform:
	var u := RDUniform.new()
	u.binding = binding
	if sampled:
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		u.add_id(_linear if linear else _nearest)
	else:
		u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u.add_id(tex)
	return u

func scratch(buffers: RenderSceneBuffersRD, id: StringName, format: RenderingDevice.DataFormat, size: Vector2i) -> RID:
	if buffers.has_texture(&"rrg", id):
		if buffers.get_texture_format(&"rrg", id).width == size.x and buffers.get_texture_format(&"rrg", id).height == size.y:
			return buffers.get_texture(&"rrg", id)
		buffers.clear_context(&"rrg")
	var use := RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	return buffers.create_texture(&"rrg", id, format, use, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)

func run_pass(path: String, uniforms: Array, push: PackedFloat32Array, size: Vector2i) -> void:
	if not _pipes.has(path):
		return
	while push.size() % 4 != 0: push.append(0.0)
	var set0 := UniformSetCacheRD.get_cache(_shaders[path], 0, uniforms)
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, _pipes[path])
	rd.compute_list_bind_uniform_set(list, set0, 0)
	var bytes := push.to_byte_array()
	rd.compute_list_set_push_constant(list, bytes, bytes.size())
	rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	rd.compute_list_end()
