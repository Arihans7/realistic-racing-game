class_name WeatherAir
extends Node3D
## What flies around the camera: rain near and far, splashes on the road, grains of sand and gusts of dust.
## Every kind is one mesh that the vertex shader keeps around the camera, so nothing is simulated.

const FALL := 9.2            # m/s, a large drop
const WIND := Vector3(0.92, 0.0, 0.39)      # where it blows, as the plants bend
const NEAR := Vector3(20, 12, 20)
const FAR := Vector3(84, 34, 84)
const GRAINS := Vector3(30, 5, 30)
const GUSTS := Vector3(110, 1, 110)
var rain := _mesh("streaks", 7000)
var curtain := _mesh("streaks", 5200)
var splashes := _mesh("splash", 1500)
var grains := _mesh("streaks", 3600)
var gusts := _mesh("gusts", 42)
var track: Track
var _on := true
var _fallen := {}            # how far each kind has come, by mesh
var _eye := Vector3.INF
var _eye_speed := Vector3.ZERO
var _road := Transform3D.IDENTITY
var _tick := 0

func _init() -> void:
	for m in [rain, curtain, splashes, grains, gusts]:
		add_child(m)
		m.visible = false
	_tell(rain, {"box": NEAR, "width": 0.0016, "open_for": 0.012})
	_tell(curtain, {"box": FAR, "width": 0.006, "open_for": 0.020})
	_tell(grains, {"box": GRAINS, "width": 0.0014, "open_for": 0.014, "low": 1.0})
	_tell(gusts, {"box": GUSTS, "puff_tex": CarEffects.puff_texture()})

func show_all(on: bool) -> void:
	_on = on
	visible = on

func _mesh(shader: String, count: int) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 + count
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in count:
		var at := Vector3(rng.randf(), rng.randf(), rng.randf())
		for c in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			v.append(at)
			uv.append(c)
		for k in [0, 1, 2, 1, 3, 2]: idx.append(i * 4 + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.custom_aabb = AABB(Vector3.ONE * -9000, Vector3.ONE * 18000)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://weather/%s.gdshader" % shader)
	var out := MeshInstance3D.new()
	out.mesh = m
	out.material_override = mat
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.ignore_occlusion_culling = true
	out.layers = 2      # not in the car's own reflections
	return out

func _tell(m: MeshInstance3D, values: Dictionary) -> void:
	for k in values: (m.material_override as ShaderMaterial).set_shader_parameter(k, values[k])

## w: the weather now. shelter: 1 deep in the tunnel. car: may be null.
func follow(dt: float, w: Dictionary, shelter: float, car: Car) -> void:
	var wet: float = w.rain if _on and shelter < 0.9 else 0.0
	var dusty: float = w.dust if _on and shelter < 0.9 else 0.0
	rain.visible = wet > 0.0
	curtain.visible = wet > 0.0
	splashes.visible = wet > 0.0
	grains.visible = dusty > 0.0
	gusts.visible = dusty > 0.0
	var cam := get_viewport().get_camera_3d()
	if cam == null or wet + dusty <= 0.0:
		_eye = Vector3.INF
		return
	var eye := cam.global_position
	var speed := (eye - _eye) / maxf(dt, 0.001) if _eye.is_finite() else Vector3.ZERO
	if speed.length() < 130.0: _eye_speed = _eye_speed.lerp(speed, 1.0 - exp(-18.0 * dt))      # faster is a cut to another place
	_eye = eye
	var blow: Vector3 = WIND * w.wind
	var haze: Color = w.haze_color
	_step(rain, dt, blow * 1.6 + Vector3.DOWN * FALL, NEAR, {"amount": wet, "color": Color(haze.r * 1.6 + 0.35, haze.g * 1.6 + 0.35, haze.b * 1.6 + 0.35, 0.85)})
	_step(curtain, dt, blow * 1.6 + Vector3.DOWN * FALL, FAR, {"amount": wet, "color": Color(haze.r * 1.7 + 0.1, haze.g * 1.7 + 0.1, haze.b * 1.7 + 0.1, 0.55)})
	_step(grains, dt, blow * 5.0, GRAINS, {"amount": dusty, "color": Color(haze.r * 1.5, haze.g * 1.5, haze.b * 1.5, 0.9)})
	_step(gusts, dt, blow * 4.0, GUSTS, {"amount": dusty, "color": Color(haze.r * 1.12, haze.g * 1.12, haze.b * 1.12, 0.20)})
	_tick += 1
	var near_roof := false
	var roof := track.roof() if track else PackedVector3Array()
	if roof.size() > 1: near_roof = minf(eye.distance_to(roof[0]), eye.distance_to(roof[-1])) < 75.0
	for m in [rain, curtain, grains]:
		_tell(m, {"roofs": roof.size() if near_roof else 0})
		if near_roof: _tell(m, {"roof": Array(roof).map(func(p): return Vector4(p.x, p.y, p.z, 0))})
	if car == null: return
	var box := car.get_global_transform_interpolated()
	box.origin += box.basis * Vector3(0, car.spec.size.y * 0.5 - car.spec.cg_height, -car.spec.body_ahead)
	for m in [rain, curtain, splashes, grains]: _tell(m, {"car_inverse": box.affine_inverse(), "car_half": car.spec.size * 0.5})
	if wet > 0.0 and track and track.curve:
		if _tick % 6 == 1: _road = track.road_transform(track.curve.get_closest_offset(eye))
		var foot := box.origin - box.basis.y * car.spec.size.y * 0.5
		for wheel in car.wheels:
			if wheel.contact: foot = wheel.point
		_tell(splashes, {"amount": wet, "plane_at": foot, "plane_up": _road.basis.y, "road_at": _road.origin, "road_right": _road.basis.x, "half_width": track.half_width - 0.3,
			"color": Color(haze.r * 2.2 + 0.15, haze.g * 2.2 + 0.15, haze.b * 2.2 + 0.15, 0.55)})
	_tell(gusts, {"ground": box.origin.y - 0.7})

func _step(m: MeshInstance3D, dt: float, speed: Vector3, box: Vector3, values: Dictionary) -> void:
	if not m.visible: return
	_fallen[m] = (_fallen.get(m, Vector3.ZERO) + speed * dt).posmodv(box)
	values.merge({"drift": _fallen[m], "speed": speed, "eye_speed": _eye_speed})
	_tell(m, values)
