class_name TrafficCar
extends RigidBody3D
## One ordinary car. A driver's numbers move it along the road; the physics only take over when it is hit.
## The origin is on the ground in the middle of the car, forward is -Z.

const DIR := "res://assets/cars/traffic/"
## mass in kg, cg: height of the centre of gravity, wish: slowest and fastest cruising speed in m/s
const TYPES := {
	&"civic": {"mass": 1090.0, "cg": 0.50, "wish": Vector2(23.0, 28.0)},
	&"crown": {"mass": 1480.0, "cg": 0.54, "wish": Vector2(21.0, 25.0)},
	&"victoria": {"mass": 1870.0, "cg": 0.55, "wish": Vector2(21.0, 26.0)},
	&"prado": {"mass": 2150.0, "cg": 0.74, "wish": Vector2(21.0, 26.0)},
	&"van": {"mass": 1550.0, "cg": 0.72, "wish": Vector2(17.0, 21.0)},
	&"fuso": {"mass": 4200.0, "cg": 1.05, "wish": Vector2(17.0, 20.0)},
	&"bus": {"mass": 10800.0, "cg": 1.10, "wish": Vector2(15.5, 18.5)},
}
## What people really buy: mostly white, grey and black. The van and the bus come in their own colours.
const PAINTS := {
	&"civic": [Color(0.74, 0.75, 0.75), Color(0.40, 0.42, 0.44), Color(0.030, 0.050, 0.14), Color(0.36, 0.015, 0.015), Color(0.025, 0.026, 0.028)],
	&"crown": [Color(0.022, 0.024, 0.030), Color(0.70, 0.71, 0.71), Color(0.16, 0.17, 0.18), Color(0.035, 0.050, 0.085)],
	&"victoria": [Color(0.20, 0.018, 0.022), Color(0.50, 0.47, 0.40), Color(0.055, 0.075, 0.060), Color(0.68, 0.69, 0.69), Color(0.10, 0.12, 0.17)],
	&"prado": [Color(0.42, 0.44, 0.45), Color(0.74, 0.74, 0.73), Color(0.028, 0.030, 0.032), Color(0.14, 0.13, 0.11), Color(0.05, 0.075, 0.12)],
	&"van": [Color(0.025, 0.070, 0.085), Color(0.12, 0.055, 0.025), Color(0.040, 0.085, 0.045)],
	&"fuso": [Color(0.74, 0.75, 0.75), Color(0.05, 0.10, 0.22), Color(0.60, 0.61, 0.60)],
	&"bus": [Color(0.38, 0.022, 0.018), Color(0.025, 0.075, 0.19), Color(0.035, 0.13, 0.075)],
}
const NEAR := 60.0            # beyond this the light model is drawn
const SHADOW := 80.0
const WHEEL_SHADOW := 25.0    # further away the body's shadow is enough
const WHEELS := ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]

static var _parts := {}       # type: {node name: [mesh, transform]}
static var _looks := {}       # type: material
static var _glass: ShaderMaterial
static var _shade: ShaderMaterial

var type: StringName
var driver := TrafficDriver.new()
var on_road := false
var loose := false            # hit: the physics move it, the driver only brakes
var size := Vector3.ONE
var mid_y := 0.0              # height of the middle of the body
var wheel_radius := 0.33
var _tilt := Node3D.new()     # the body on its springs
var _wheels: Array[MeshInstance3D] = []
var _casts := Vector2i(-1, -1)     # whether body and wheels throw shadows now
var _drawn: Array[MeshInstance3D] = []
var _from := Transform3D.IDENTITY
var _to := Transform3D.IDENTITY
var _was_side := 0.0
var _yaw := 0.0
var _nod := Vector2.ZERO      # pitch and roll
var _roll := 0.0              # how far the wheels have turned
var lit := Vector4.ZERO       # headlamps, brake and tail lamps, left and right indicator
var horn := 0.0               # seconds it still sounds
var _waited := 0.0            # seconds behind somebody who blocks the road
var _blink := 0.0
var _hubs: Array[Vector3] = []
var _since := 0.0             # seconds since the hit
var _calm := 0.0

func _init(of: StringName = &"civic") -> void:
	type = of

static func parts(of: StringName) -> Dictionary:
	if not _parts.has(of):
		var scene: Node = load(DIR + "%s.glb" % of).instantiate()
		var found := {}
		for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false): found[String(n.name)] = [n.mesh, n.transform]
		scene.free()
		_parts[of] = found
	return _parts[of]

static func look(of: StringName) -> ShaderMaterial:
	if not _looks.has(of):
		var m := ShaderMaterial.new()
		m.shader = load("res://traffic/traffic_paint.gdshader")
		var lamps := DIR + "%s_lamps.png" % of
		if ResourceLoader.exists(lamps): m.set_shader_parameter("lamps", load(lamps))
		_looks[of] = m
	return _looks[of]

func _ready() -> void:
	add_to_group(&"traffic")
	var all := parts(type)
	var box: AABB = all.Body[0].get_aabb()
	size = Vector3(box.size.x * 0.94, box.end.y, box.size.z)
	mid_y = box.get_center().y
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	mass = TYPES[type].mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, TYPES[type].cg, 0)
	collision_layer = 2
	collision_mask = 1 | 2
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.05
	var rubber := PhysicsMaterial.new()
	rubber.friction = 0.4
	rubber.bounce = 0.05
	physics_material_override = rubber
	_shapes(box)
	add_child(_tilt)
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = load("res://traffic/traffic_glass.gdshader")
		_shade = ShaderMaterial.new()
		_shade.shader = load("res://traffic/traffic_shade.gdshader")
	for id in ["Body", "Glass", "Far"] + WHEELS:
		var m := MeshInstance3D.new()
		m.name = id
		m.mesh = all[id][0]
		m.transform = all[id][1]
		m.material_override = _glass if id == "Glass" else look(type)
		m.visibility_range_begin = NEAR if id == "Far" else 0.0
		m.visibility_range_end = 0.0 if id == "Far" else NEAR
		if id == "Glass": m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else: _drawn.append(m)
		if id in WHEELS:
			add_child(m)
			_wheels.append(m)
			_hubs.append(m.position)
		else: _tilt.add_child(m)
	wheel_radius = all.Wheel_FL[1].origin.y
	var under := MeshInstance3D.new()      # hardly any sky light gets below a car
	under.name = "Shade"
	var plane := PlaneMesh.new()
	plane.size = Vector2(box.size.x + 0.9, box.size.z + 0.9)
	under.mesh = plane
	under.material_override = _shade
	under.set_instance_shader_parameter("half", plane.size * 0.5)
	under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	under.visibility_range_end = 220.0
	under.position.y = 0.025
	add_child(under)
	set_road(false)

func _shapes(box: AABB) -> void:
	var bottom := 0.22
	var top := box.end.y
	var tall: bool = type in [&"van", &"fuso", &"bus"]
	var waist := top if tall else lerpf(bottom, top, 0.6)
	var low := BoxShape3D.new()
	low.size = Vector3(size.x, waist - bottom, size.z * 0.985)
	_shape(low, Vector3(0, (waist + bottom) * 0.5, 0))
	if tall: return
	var cabin := BoxShape3D.new()
	cabin.size = Vector3(size.x * 0.78, top - waist, size.z * 0.44)
	_shape(cabin, Vector3(0, (waist + top) * 0.5, size.z * 0.06))

func _shape(form: Shape3D, at: Vector3) -> void:
	var c := CollisionShape3D.new()
	c.shape = form
	c.position = at
	add_child(c)

## On the road for everybody to see and to hit, or put away.
func set_road(on: bool) -> void:
	on_road = on
	if loose or not on:
		loose = false
		freeze = true
		_tilt.position = Vector3.ZERO
		for i in _wheels.size(): _wheels[i].position = _hubs[i]
	visible = on
	collision_layer = 2 if on else 0
	collision_mask = 3 if on else 0

## Starts afresh somewhere on the lap.
func place(track: Track, at: float, way: int) -> void:
	var wish: Vector2 = TYPES[type].wish
	driver = TrafficDriver.new(at, way, randf_range(wish.x, wish.y))
	driver.length = size.z
	driver.wide = size.x * 0.5
	driver.room = track.half_width - size.x * 0.5 - 0.2
	_was_side = driver.side
	_yaw = 0.0
	_nod = Vector2.ZERO
	_waited = 0.0
	horn = 0.0
	lit = Vector4.ZERO
	var colour: Color = PAINTS[type].pick_random()
	var dirt := randf_range(0.03, 0.35)
	for m in _drawn:
		m.set_instance_shader_parameter("paint", colour)
		m.set_instance_shader_parameter("dirt", dirt)
		m.set_instance_shader_parameter("lit", lit)
	_to = _pose(track)
	_from = _to
	global_transform = _to
	set_road(true)
	reset_physics_interpolation()

func _pose(track: Track) -> Transform3D:
	var x := track.road_transform(driver.s)
	x = x.translated_local(Vector3(driver.side, 0, 0))
	return x * Transform3D(Basis(Vector3.UP, _yaw + (PI if driver.way < 0 else 0.0)), Vector3.ZERO)

## The driver has decided for the next dt seconds: where that leads.
func plan(track: Track, dt: float, bend: float) -> void:
	var across := (driver.side - _was_side) * driver.way / dt
	_was_side = driver.side
	_yaw = lerpf(_yaw, -atan2(across, maxf(driver.v, 1.5)), 1.0 - exp(-6.0 * dt))
	_from = _to
	_to = _pose(track)
	var lean := Vector2(driver.accel * 0.0065, driver.v * driver.v * bend * driver.way * 0.008)
	if driver.v == 0.0: lean = Vector2.ZERO
	_nod = _nod.lerp(lean.clampf(-0.055, 0.055), 1.0 - exp(-5.0 * dt))

## k: how far between the last decision and the next.
func move(k: float, dt: float, detailed: bool) -> void:
	global_transform = _from.interpolate_with(_to, k)
	if not detailed: return
	_tilt.rotation = Vector3(_nod.x, 0, _nod.y)
	_roll = fposmod(_roll + driver.v / wheel_radius * dt, TAU)
	var steer := clampf(_yaw * 0.6, -0.3, 0.3)
	for i in 4: _wheels[i].basis = Basis(Vector3.UP, steer if i < 2 else 0.0) * Basis(Vector3.RIGHT, -_roll)

## dark: rain, dust or the tunnel.
func lamps(dt: float, dark: bool) -> void:
	var signs := Vector2(1, 1) if loose else Vector2(1.0 if driver.blink < 0 else 0.0, 1.0 if driver.blink > 0 else 0.0)
	_blink = _blink + dt if signs != Vector2.ZERO else 0.0
	if fmod(_blink * 1.5, 1.0) > 0.5: signs = Vector2.ZERO
	var red := 1.0 if driver.braking and not loose or loose and _since < 6.0 else (0.25 if dark else 0.0)
	var now := Vector4(1.0 if dark else 0.0, red, signs.x, signs.y)
	if now == lit: return
	lit = now
	for m in _drawn: m.set_instance_shader_parameter("lit", lit)

## Out of patience after three seconds: the horn, and again after a while.
func wait(dt: float, blocked: bool) -> void:
	horn = maxf(horn - dt, 0.0)
	_waited = _waited + dt if blocked else 0.0
	if _waited > 3.0:
		horn = randf_range(0.4, 1.3)
		_waited = randf_range(-6.0, -2.0)

## Shadows cost most of all, so only near cars throw one.
func seen_from(distance: float) -> void:
	var body := distance < SHADOW
	var wheels := distance < WHEEL_SHADOW
	if _casts == Vector2i(int(body), int(wheels)): return
	_casts = Vector2i(int(body), int(wheels))
	for m in _drawn:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (wheels if m in _wheels else body) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Lets go of the car just before something touches it, with the speed it has: from here on both weights count.
func release() -> void:
	if loose and not freeze: return
	var speed := -global_basis.z * (driver.v if not loose else 0.0)
	loose = true
	freeze = false
	sleeping = false
	linear_velocity = speed
	angular_velocity = Vector3.ZERO
	_since = 0.0
	_calm = 0.0
	driver.stop()

## The box around it as seen from above, for telling who is about to touch whom: middle, forward, half size.
func outline() -> Array:
	return [global_position, -global_basis.z, Vector2(size.x, size.z) * 0.5]

## Four springs with a tyre each; after a moment of fright the driver stands on the brake.
func _physics_process(dt: float) -> void:
	if not loose or freeze: return
	_since += dt
	var up := global_basis.y
	var forward := -global_basis.z
	var right := global_basis.x
	var heart := to_global(center_of_mass)
	var corner := mass * 0.25
	var k := corner * pow(TAU * 1.7, 2.0)
	var stopping := clampf((_since - 0.5) * 1.5, 0.03, 0.75)
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	for i in 4:
		var top := global_transform * (_hubs[i] + Vector3.UP * 0.35)
		ray.from = top
		ray.to = top - up * (0.35 + wheel_radius + 0.14)
		var hit := space.intersect_ray(ray)
		var pressed := -0.14
		if not hit.is_empty() and up.dot(hit.normal) > 0.2:
			pressed = 0.35 + wheel_radius - top.distance_to(hit.position)
			var at: Vector3 = hit.position
			var v := linear_velocity + angular_velocity.cross(at - heart)
			var load := clampf(corner * 9.8 + k * pressed - 0.7 * sqrt(k * corner) * v.dot(hit.normal), 0.0, mass * 12.0)
			if pressed > 0.12: load += k * 5.0 * (pressed - 0.12)
			var grip: float = Surfaces.grip(Car.surface_of(hit.collider, at), at).mu
			var most := corner / dt * 0.3      # never more than it takes to stop
			var slide := v.dot(right)
			var along := v.dot(forward)
			var push := -right * clampf(slide * most, -load * grip * 0.85, load * grip * 0.85) - forward * clampf(along * most, -load * grip * stopping, load * grip * stopping)
			apply_force(hit.normal * load + push, at - global_position)
		_wheels[i].position = _hubs[i] + Vector3.UP * clampf(pressed, -0.10, 0.10)
	_roll = fposmod(_roll + linear_velocity.dot(forward) / wheel_radius * dt * (1.0 if stopping < 0.6 else 0.0), TAU)
	for w in _wheels: w.basis = Basis(Vector3.RIGHT, -_roll)
	_tilt.rotation = _tilt.rotation.lerp(Vector3.ZERO, 0.05)
	_calm = _calm + dt if linear_velocity.length() < 0.12 and angular_velocity.length() < 0.12 else 0.0
	if _calm > 1.0: freeze = true
