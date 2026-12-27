class_name AmbientOcclusion
extends ScreenPass
## Soft contact shadows worked out from depth alone, at half resolution. Godot's own version makes every surface
## draw an extra normal pass, which cost 3.3 ms on the RTX 3050 whatever its quality setting.

const DIR := "res://ambient_occlusion/"
var radius := 1.1
var strength := 1.0
var _frame := 0

func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	super()

func shader_paths() -> Array[String]:
	return [DIR + "occlusion.glsl", DIR + "blur.glsl", DIR + "apply.glsl"]

func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if rd == null or buffers == null:
		return
	var full := buffers.get_internal_size()
	var half := Vector2i(ceili(full.x / 2.0), ceili(full.y / 2.0))
	if full.x < 8 or full.y < 8:
		return
	_frame = (_frame + 1) % 64
	var p := (data.get_render_scene_data() as RenderSceneDataRD).get_cam_projection()
	var lens := [p.z.z, p.w.z, 1.0 / p.x.x, 1.0 / absf(p.y.y)]
	var raw := scratch(buffers, &"ao_raw", RenderingDevice.DATA_FORMAT_R16G16_SFLOAT, half)
	var soft := scratch(buffers, &"ao_soft", RenderingDevice.DATA_FORMAT_R16G16_SFLOAT, half)
	var depth := buffers.get_depth_layer(0)
	run_pass(DIR + "occlusion.glsl", [_uniform(0, depth, true), _uniform(1, raw, false)], PackedFloat32Array(lens + [half.x, half.y, radius, _frame]), half)
	run_pass(DIR + "blur.glsl", [_uniform(0, raw, true), _uniform(1, soft, false)], PackedFloat32Array([half.x, half.y, 0, 0]), half)
	run_pass(DIR + "apply.glsl", [_uniform(0, soft, true), _uniform(1, buffers.get_color_layer(0), false), _uniform(2, depth, true)], PackedFloat32Array(lens + [full.x, full.y, strength, 0]), full)
