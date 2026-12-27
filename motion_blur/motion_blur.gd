class_name MotionBlur
extends ScreenPass
## Streaks along the way each pixel moved since the last frame. The car travels with the camera, so it stays sharp by itself.

const PATH := "res://motion_blur/motion_blur.glsl"
const COPY := "res://motion_blur/copy.glsl"
var strength := 0.6      # 0 none, 1 a full frame of 1/60 s
var cut := false         # the camera jumped: the next picture has no streaks
var _before := Transform3D.IDENTITY
var _lens := Projection.IDENTITY
var _seen := 0
var _tick := 0

func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	needs_motion_vectors = true
	super()

func shader_paths() -> Array[String]:
	return [PATH, COPY]

func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if rd == null or buffers == null:
		return
	var scene := data.get_render_scene_data() as RenderSceneDataRD
	var lens := scene.get_cam_projection()
	var cam := scene.get_cam_transform()
	var was := _before
	var was_lens := _lens
	var now := Time.get_ticks_usec()
	var dt := (now - _seen) / 1e6
	_before = cam
	_lens = lens
	_seen = now
	_tick = (_tick + 1) % 64
	var jumped := cut
	cut = false
	if strength <= 0.0 or jumped or dt > 0.25 or was.origin.distance_to(cam.origin) > 12.0:
		return
	var move := was_lens * Projection(was.affine_inverse() * cam) * lens.inverse()   # this frame's screen to the last one's
	var size := buffers.get_internal_size()
	var out := scratch(buffers, &"blur", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, size)
	var push := PackedFloat32Array()
	for c in 4:
		for r in 4: push.append(move[c][r])
	push.append_array([size.x, size.y, strength * clampf(1.0 / 60.0 / maxf(dt, 0.001), 0.3, 2.0), _tick])
	run_pass(PATH, [_uniform(0, buffers.get_color_layer(0), true, true), _uniform(1, buffers.get_depth_layer(0), true), _uniform(2, buffers.get_velocity_layer(0), true), _uniform(3, out, false)], push, size)
	run_pass(COPY, [_uniform(0, out, true), _uniform(1, buffers.get_color_layer(0), false)], PackedFloat32Array([size.x, size.y]), size)
