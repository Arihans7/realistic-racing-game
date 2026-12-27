class_name AtmosphericScattering
extends ScreenPass
## Air between the camera and what it sees: blue light scattered in from the sky, warm light towards the sun, thicker near the sea.

const PATH := "res://atmospheric_scattering/scattering.glsl"
var sun_dir := Vector3.UP
var warm := Color(1.0, 0.62, 0.34)
var cool := Color(0.40, 0.55, 0.78)
var thickness := 1.0
var brightness := 1.0
var haze := 0.0              # rain or dust in the air, per metre
var haze_color := Color(0.7, 0.7, 0.7)
var haze_glow := 0.0         # how much brighter it is towards the sun

func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	super()

func shader_paths() -> Array[String]:
	return [PATH]

func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if rd == null or buffers == null:
		return
	var full := buffers.get_internal_size()
	var scene := data.get_render_scene_data() as RenderSceneDataRD
	var p := scene.get_cam_projection()
	var cam := scene.get_cam_transform()
	var s := cam.basis.inverse() * sun_dir     # sun and up as the camera sees them
	var u := cam.basis.inverse() * Vector3.UP
	run_pass(PATH, [_uniform(0, buffers.get_depth_layer(0), true), _uniform(1, buffers.get_color_layer(0), false)], PackedFloat32Array([
		p.z.z, p.w.z, 1.0 / p.x.x, 1.0 / absf(p.y.y), s.x, s.y, s.z, maxf(cam.origin.y, 0.0), u.x, u.y, u.z, thickness,
		warm.r * brightness, warm.g * brightness, warm.b * brightness, full.x, cool.r * brightness, cool.g * brightness, cool.b * brightness, full.y,
		haze_color.r, haze_color.g, haze_color.b, haze, haze_glow]), full)
