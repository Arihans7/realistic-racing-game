class_name Rider
extends Node3D
## The rider on a motorbike (from tools/prepare_rider.py). Hands stay on the grips and boots on the pegs, the rest follows
## the ride: tucked in at speed, sitting up under braking, hanging off towards the bend with the eyes on the horizon,
## a foot on the ground when standing. In a crash the bones go over to bodies of the physics engine.

const FILES := "res://assets/rider/rider"
const FLESH := {   # bodies of the fall: [from joint, to joint, radius, mass]
	"Hips": ["Hips", "Chest", 0.14, 30.0], "Chest": ["Chest", "Neck", 0.15, 20.0], "Head": ["Head", "", 0.13, 7.0],
	"UpperArm_L": ["Shoulder_L", "Elbow_L", 0.055, 3.0], "ForeArm_L": ["Elbow_L", "Wrist_L", 0.05, 3.0], "Thigh_L": ["Hip_L", "Knee_L", 0.08, 8.0], "Shin_L": ["Knee_L", "Ankle_L", 0.06, 6.0],
	"UpperArm_R": ["Shoulder_R", "Elbow_R", 0.055, 3.0], "ForeArm_R": ["Elbow_R", "Wrist_R", 0.05, 3.0], "Thigh_R": ["Hip_R", "Knee_R", 0.08, 8.0], "Shin_R": ["Knee_R", "Ankle_R", 0.06, 6.0]}
const HELD := {"Chest": ["Hips", "Chest", 35.0], "Head": ["Chest", "Neck", 45.0], "UpperArm_L": ["Chest", "Shoulder_L", 80.0], "ForeArm_L": ["UpperArm_L", "Elbow_L", 65.0], "UpperArm_R": ["Chest", "Shoulder_R", 80.0], "ForeArm_R": ["UpperArm_R", "Elbow_R", 65.0],
	"Thigh_L": ["Hips", "Hip_L", 60.0], "Shin_L": ["Thigh_L", "Knee_L", 60.0], "Thigh_R": ["Hips", "Hip_R", 60.0], "Shin_R": ["Thigh_R", "Knee_R", 60.0]}
const CARRIED := {"Spine": "Hips", "Neck": "Chest", "Collar_L": "Chest", "Collar_R": "Chest", "Hand_L": "ForeArm_L", "Hand_R": "ForeArm_R", "Foot_L": "Shin_L", "Foot_R": "Shin_R"}

var bike: Bike
var model: BikeModel
var bodies := {}              # bone: RigidBody3D, only while lying about
var tuck := 0.0               # 0 sitting up, 1 behind the screen
var hang := 0.0               # -1 .. 1, off the bike to the left or right
var stand := 1.0              # 1: left foot on the ground
var joints := {}
var _bones: Skeleton3D
var _rest := {}               # bone: rest pose in the skeleton
var _index := {}
var _now := {}                # bone: pose now
var _suit := ShaderMaterial.new()
var _helmet := ShaderMaterial.new()
var _head_mesh: MeshInstance3D
var _look := 0.0
var _brace := 0.0

func _ready() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILES + ".json"))
	for k in raw: joints[k] = Vector3(raw[k][0], raw[k][1], raw[k][2])
	var body: Node3D = load(FILES + ".glb").instantiate()
	add_child(body)
	_bones = body.find_children("*", "Skeleton3D", true, false)[0]
	for i in _bones.get_bone_count():
		_index[_bones.get_bone_name(i)] = i
		_rest[_bones.get_bone_name(i)] = _bones.get_bone_global_rest(i)
	for pair in [[_suit, "rider_suit"], [_helmet, "rider_helmet"]]: pair[0].shader = load("res://pbr_material/%s.gdshader" % pair[1])
	for m in _bones.find_children("*", "MeshInstance3D", true, false):
		m.material_override = _helmet if m.name.begins_with("Helmet") else _suit
		if m.name.begins_with("Helmet"): _head_mesh = m
	bike.fell.connect(fall_off)
	bike.remounted.connect(get_on)
	pose(0.0)

func wear(color: Color) -> void:
	_suit.set_shader_parameter(&"color", color)
	_helmet.set_shader_parameter(&"color", color)

func soiled(dirt: float, color: Color) -> void:
	for m in [_suit, _helmet]:
		m.set_shader_parameter(&"dirt", dirt)
		m.set_shader_parameter(&"dirt_color", color)

func eye() -> Vector3:
	return _now.Head * (_rest.Head.affine_inverse() * (joints.Head + Vector3(0, 0.068, 0.0)))

func _process(dt: float) -> void:
	if bodies.is_empty(): pose(dt)
	else: _follow_bodies()
	if bodies.is_empty(): bike.spec.eye = eye() + model._model.position
	var cam := get_viewport().get_camera_3d() as ChaseCamera
	var inside := cam != null and cam.car == bike and cam.mode == ChaseCamera.Mode.COCKPIT and bodies.is_empty() and not cam.look_back
	_head_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if inside else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## An orientation from a main direction and a second one that need not be exactly across.
static func frame(way: Vector3, across: Vector3) -> Basis:
	var y := way.normalized()
	var x := y.cross(across).normalized()
	return Basis(x, y, x.cross(y))

func _put(bone: String, turn: Basis, at: Vector3) -> void:
	var p := Transform3D(turn * _rest[bone].basis, at)
	_now[bone] = p
	_bones.set_bone_global_pose(_index[bone], p)

## A joint of the resting body after its bone has moved.
func _moved(bone: String, joint: String) -> Vector3:
	return _now[bone] * (_rest[bone].affine_inverse() * joints[joint])

## Bends a limb of two bones from its root to the target; `out` is where the middle joint points.
func _limb(upper: String, lower: String, a: String, b: String, c: String, root: Vector3, target: Vector3, out: Vector3, rest_out: Vector3) -> void:
	var l1: float = joints[a].distance_to(joints[b])
	var l2: float = joints[b].distance_to(joints[c])
	var d := target - root
	var far := clampf(d.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.998)
	var way := d.normalized()
	var side := out.slide(way).normalized()
	var t := (l1 * l1 - l2 * l2 + far * far) / (2.0 * far)
	var mid := root + way * t + side * sqrt(maxf(l1 * l1 - t * t, 0.0))
	var end := root + way * far
	_put(upper, frame(mid - root, side) * frame(joints[b] - joints[a], rest_out).inverse(), root)
	_put(lower, frame(end - mid, side) * frame(joints[c] - joints[b], rest_out).inverse(), mid)

## Where the wrist must be, and how the hand is turned, to hold on.
func _arm(tag: String) -> Array:
	var hold := model.grip(tag)
	var shoulder := _moved("Collar_" + tag, "Shoulder_" + tag)
	var reach: Vector3 = ((hold[0] - shoulder).normalized() + Vector3(0, -0.10, -0.55)).slide(hold[1]).normalized()
	var hand: Basis = frame(reach, hold[1]) * frame(joints["HandWay_" + tag], joints["GripAxis_" + tag]).inverse()
	return [hold[0] - hand * (joints["Grip_" + tag] - joints["Wrist_" + tag]), hand]

func pose(dt: float) -> void:
	var v := absf(bike.speed_mps)
	var lean := bike.lean
	var ease := func(rate: float) -> float: return 1.0 - exp(-rate * dt) if dt > 0.0 else 1.0
	_brace = lerpf(_brace, bike.brake if v > 3.0 else 0.0, ease.call(7.0))
	tuck = lerpf(tuck, bike.tuck, ease.call(6.0))
	hang = lerpf(hang, signf(lean) * smoothstep(0.30, 0.85, absf(lean)) * smoothstep(5.0, 14.0, v), ease.call(5.0))
	stand = lerpf(stand, 1.0 - smoothstep(1.2, 3.0, v), ease.call(6.0))
	_look = lerpf(_look, clampf(lean * 0.75 + bike.wheels[0].steer * 0.5, -0.8, 0.8), ease.call(5.0))
	var seat := model.spot("Seat")
	# trunk
	var bow := lerpf(deg_to_rad(53.0), deg_to_rad(81.0), tuck) - _brace * deg_to_rad(6.0) - stand * deg_to_rad(9.0)
	var roll := hang * 0.20 + lean * 0.10
	var yaw := hang * 0.16
	var tilt := func(k: float, turn: float) -> Basis: return Basis(Vector3.UP, -yaw * turn) * Basis(Vector3.BACK, -roll * turn) * Basis(Vector3.RIGHT, -bow * k)
	var hips := seat + Vector3(hang * 0.13 - stand * 0.065, 0.125 - stand * 0.015 - absf(hang) * 0.035, 0.04 + tuck * 0.13 - _brace * 0.03)
	var full: float = joints.Shoulder_L.distance_to(joints.Elbow_L) + joints.Elbow_L.distance_to(joints.Wrist_L)
	for i in 10:      # bends down further and hangs off less if an arm would not reach its grip
		_put("Hips", tilt.call(0.62, 0.5), hips)
		_put("Spine", tilt.call(0.92, 0.8), _moved("Hips", "Spine"))
		_put("Chest", tilt.call(1.16, 1.0), _moved("Spine", "Chest"))
		var short := 0.0
		for tag in ["L", "R"]:
			_put("Collar_" + tag, tilt.call(1.10, 1.0) * Basis(Vector3.UP, 0.22 if tag == "R" else -0.22), _moved("Chest", "Collar_" + tag))
			var arm := _arm(tag)
			short = maxf(short, _moved("Collar_" + tag, "Shoulder_" + tag).distance_to(arm[0]) - full * 0.975)
		if short <= 0.0: break
		bow += short * 1.8
		yaw *= 0.6
		roll *= 0.7
		hips.x *= 0.965
	# the head stays upright against the horizon as far as a neck can
	var level := Basis(Vector3.BACK, lean * 0.55) * Basis(Vector3.UP, -_look) * Basis(Vector3.RIGHT, deg_to_rad(lerpf(-7.0, 2.0, tuck)))
	_put("Neck", tilt.call(0.62, 1.0).slerp(level, 0.35), _moved("Chest", "Neck"))
	_put("Head", level, _moved("Neck", "Head"))
	for tag in ["L", "R"]:
		var s := -1.0 if tag == "L" else 1.0
		# arms
		var shoulder := _moved("Collar_" + tag, "Shoulder_" + tag)
		var arm := _arm(tag)
		var wrist: Vector3 = arm[0]
		var hand: Basis = arm[1]
		_limb("UpperArm_" + tag, "ForeArm_" + tag, "Shoulder_" + tag, "Elbow_" + tag, "Wrist_" + tag, shoulder, wrist, Vector3(s * (0.9 + 0.3 * tuck), -0.75, 0.25), Vector3(s, 0, 0.9))
		_put("Hand_" + tag, hand, _moved("ForeArm_" + tag, "Wrist_" + tag))
		# legs
		var hip := _moved("Hips", "Hip_" + tag)
		var on_peg := Basis(Vector3.UP, -s * 0.10) * Basis(Vector3.RIGHT, deg_to_rad(-16.0))
		var ball: Vector3 = (joints["Toe_" + tag] as Vector3).lerp(joints["Ankle_" + tag], 0.18) + Vector3(-s * 0.012, -0.036, 0)
		var ankle: Vector3 = model.spot("Peg_" + tag) + Vector3(s * 0.012, 0.016, 0) - on_peg * (ball - joints["Ankle_" + tag])
		var foot := on_peg
		var open := clampf(hang * s, 0.0, 1.0)         # the knee on the inside points at the road
		var out := Vector3(s * (0.30 + 1.5 * open), 0.25 - 0.3 * open, -1.0)
		if tag == "L" and stand > 0.001:
			var flat := Basis(Vector3.BACK, lean) * Basis(Vector3.UP, 0.25) * Basis(Vector3.RIGHT, -0.16)      # the heel hardly touches
			var down: Vector3 = Vector3(-0.30, joints.Ankle_L.y + 0.024 - 0.30 * tan(lean) * -1.0, 0.03)
			var lift := sin(stand * PI) * 0.06
			ankle = ankle.lerp(down, stand) + Vector3(-lift, 0, 0)
			foot = Basis(on_peg.get_rotation_quaternion().slerp(flat.get_rotation_quaternion(), stand))
			out = out.lerp(Vector3(-0.35, 0, -1.0), stand)
		_limb("Thigh_" + tag, "Shin_" + tag, "Hip_" + tag, "Knee_" + tag, "Ankle_" + tag, hip, ankle, out, Vector3(0, 0, -1))
		_put("Foot_" + tag, foot, _moved("Shin_" + tag, "Ankle_" + tag))

# --- the fall ---

func fall_off() -> void:
	if not bodies.is_empty() or not is_inside_tree(): return
	var world := bike.get_parent()
	var here := bike.global_transform * model._model.transform * transform * _bones.transform
	for bone in FLESH:
		var f: Array = FLESH[bone]
		var b := RigidBody3D.new()
		b.mass = f[3]
		b.collision_layer = 0
		b.collision_mask = 1
		b.linear_damp = 0.05
		b.angular_damp = 1.6
		b.continuous_cd = true
		var skin := PhysicsMaterial.new()
		skin.friction = 0.62
		skin.bounce = 0.08
		b.physics_material_override = skin
		var to_bone: Transform3D = _rest[bone].affine_inverse()
		var a: Vector3 = to_bone * joints[f[0]]
		var c := CollisionShape3D.new()
		if f[1] == "":
			var ball := SphereShape3D.new()
			ball.radius = f[2]
			c.shape = ball
			c.position = to_bone * (joints[f[0]] + Vector3(0, 0.08, -0.02))
		else:
			var z: Vector3 = to_bone * joints[f[1]]
			var rod := CapsuleShape3D.new()
			rod.radius = f[2]
			rod.height = maxf(a.distance_to(z) + f[2] * 1.1, f[2] * 2.02)
			c.shape = rod
			c.transform = Transform3D(frame(z - a, Vector3.RIGHT if absf((z - a).normalized().x) < 0.9 else Vector3.UP), (a + z) * 0.5)
		b.add_child(c)
		world.add_child(b)
		b.global_transform = here * _now[bone]
		b.reset_physics_interpolation()
		b.linear_velocity = bike._before + Vector3.UP * 1.2 + bike.angular_velocity.cross(b.global_position - bike.global_position) * 0.3
		b.angular_velocity = bike.angular_velocity * 0.4 + bike.global_basis.x * -clampf(bike._before.length() * 0.10, 0.0, 3.0)
		bodies[bone] = b
	for bone in HELD:
		var h: Array = HELD[bone]
		var j := ConeTwistJoint3D.new()
		j.swing_span = deg_to_rad(h[2])
		j.twist_span = deg_to_rad(25.0)
		bodies[bone].add_child(j)
		j.global_transform = here * Transform3D(Basis.IDENTITY, _moved(bone, h[1]))
		j.node_a = j.get_path_to(bodies[h[0]])
		j.node_b = j.get_path_to(bodies[bone])
	top_level = true
	global_transform = Transform3D.IDENTITY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	reset_physics_interpolation()

func get_on() -> void:
	for b in bodies.values(): b.queue_free()
	bodies.clear()
	top_level = false
	transform = Transform3D.IDENTITY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	stand = 1.0
	hang = 0.0
	tuck = 0.0
	pose(0.0)
	reset_physics_interpolation()

func _exit_tree() -> void:
	for b in bodies.values(): b.queue_free()
	bodies.clear()

func _follow_bodies() -> void:
	var back := _bones.global_transform.affine_inverse()
	for bone in FLESH:
		_now[bone] = back * bodies[bone].get_global_transform_interpolated()
	for bone in CARRIED: _now[bone] = _now[CARRIED[bone]] * (_rest[CARRIED[bone]].affine_inverse() * _rest[bone])
	for i in _bones.get_bone_count(): _bones.set_bone_global_pose(i, _now[_bones.get_bone_name(i)])      # parents come first
