class_name ChaseCamera
extends Camera3D
## Follows the car like a camera car would: looks where it travels, drops back under power, widens with speed.
## FREE: the mouse turns it round the car. CINEMATIC: cuts between filmed shots.

signal jumped        # the picture changes at once instead of moving
enum Mode { CHASE, HOOD, COCKPIT, FREE, CINEMATIC }
const GAP := Vector2(0.45, 11.0)      # free camera: nearest and farthest from the bodywork, metres
var car: Car
var track: Track
var film := CinematicShots.new()
var mode := Mode.CHASE
var look_back := false:
	set(on):
		if on != look_back: jumped.emit()
		look_back = on
var _heading := Vector3.FORWARD
var _bank := 0.0
var _pull := 0.0
var _height := 0.0
var _shake := 0.0
var _sway := Vector3.ZERO
var _glance := 0.0
var _last_speed := 0.0
var _turn := Vector2(0.6, 0.22)       # free camera: angle round the car and height angle, wanted and shown
var _turn_now := Vector2(0.6, 0.22)
var _gap := 3.2
var _gap_now := 3.2

func _ready() -> void:
	near = 0.1
	far = 6000.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func snap() -> void:
	_heading = (-car.global_basis.z * Vector3(1, 0, 1)).normalized()      # flat from the start: a leftover height would shrink until slerp cannot divide by it
	_height = car.global_position.y
	_pull = 0.0
	_last_speed = 0.0
	film.restart()
	jumped.emit()

## Free camera: mouse movement in pixels.
func orbit(by: Vector2) -> void:
	_turn.x = _turn.x - by.x * 0.005
	_turn.y = clampf(_turn.y + by.y * 0.004, -0.35, 1.45)

## Free camera: steps of the mouse wheel, + is farther.
func zoom(steps: float) -> void:
	_gap = clampf(_gap * pow(1.15, steps), GAP.x, GAP.y)

## How much a car passing a camera beside the road bends its sound: above 1 coming, below 1 going.
func doppler() -> float:
	if mode != Mode.CINEMATIC or film.kind != CinematicShots.Kind.ROADSIDE: return 1.0
	return 343.0 / (343.0 - clampf(car.linear_velocity.dot((film.eye - car.global_position).normalized()), -120.0, 120.0))

## Chase, hood, cockpit; cars without a cabin skip the last.
func next_mode() -> void:
	mode = ((mode + 1) % (3 if car.spec.eye != Vector3.ZERO else 2)) as Mode
	jumped.emit()

func _process(dt: float) -> void:
	if car == null:
		return
	dt = minf(dt, 0.05)
	var xf := car.get_global_transform_interpolated()
	var speed := car.speed_mps
	var forward := -xf.basis.z
	var accel := (speed - _last_speed) / maxf(dt, 0.001)
	_last_speed = speed
	_shake = maxf(lerpf(_shake, 0.0, 1.0 - exp(-6.0 * dt)), clampf(car.impact * 0.02, 0.0, 0.25))
	var jolt := Vector3(randf() - 0.5, randf() - 0.5, 0) * (_shake + clampf(speed - 45.0, 0.0, 50.0) * 0.00012)
	if mode == Mode.FREE:
		_free(dt, xf)
		return
	if mode == Mode.CINEMATIC:
		if film.step(dt, car, xf, track): jumped.emit()
		near = 0.1
		fov = film.fov
		global_position = film.eye + jolt * 0.2
		look_at(film.look, Vector3.UP)
		return
	# in a detailed car, looking back from inside shows a headrest and from the bonnet the windscreen: use the outside view
	var bike := car as Bike
	var outside := mode == Mode.CHASE or (look_back and car.spec.eye != Vector3.ZERO) or (bike != null and bike.crashed)
	near = 0.04 if mode == Mode.COCKPIT and not outside else 0.1
	if not outside:
		_heading = (forward * Vector3(1, 0, 1)).normalized()   # so the outside view starts in the right place
		_height = xf.origin.y
	if mode == Mode.COCKPIT and not outside:
		_sway = _sway.lerp(Vector3(clampf(car.angular_velocity.dot(xf.basis.y) * speed * 0.0016, -0.03, 0.03), 0, clampf(accel * 0.0016, -0.035, 0.02)), 1.0 - exp(-5.0 * dt))
		_glance = lerpf(_glance, -car.wheels[0].steer * 0.35, 1.0 - exp(-4.0 * dt))   # drivers look into the corner
		var turn := Basis(Vector3.UP, _glance) * Basis(Vector3.RIGHT, deg_to_rad(-4.0))
		if bike: turn = Basis(Vector3.BACK, bike.lean * 0.55) * Basis(Vector3.UP, -clampf(bike.lean * 0.38, -0.35, 0.35)) * Basis(Vector3.RIGHT, -bike.pitch * 0.6 + deg_to_rad(-17.0))      # riders keep their head level
		global_transform = Transform3D(xf.basis * turn, xf * (car.spec.eye + _sway * (0.4 if bike else 1.0)) + jolt * 0.15)
		fov = lerpf(56.0, 62.0, clampf(speed / 90.0, 0.0, 1.0)) if bike == null else lerpf(72.0, 80.0, clampf(speed / 80.0, 0.0, 1.0))
		return
	if mode == Mode.HOOD and not outside:
		var spot := Vector3(0, car.spec.size.y - car.spec.cg_height + 0.02, -car.spec.size.z * 0.10)
		if car.spec.eye != Vector3.ZERO: spot = car.spec.bonnet
		var view := xf.basis if not look_back else xf.basis.rotated(xf.basis.y, PI)
		global_transform = Transform3D(view, xf * spot + jolt * 0.3)
		fov = lerpf(62.0, 74.0, clampf(speed / 90.0, 0.0, 1.0))
		return
	var travel := car.linear_velocity * Vector3(1, 0, 1)
	var flat := (forward * Vector3(1, 0, 1)).normalized()
	var aim := flat
	if travel.length() > 4.0 and travel.dot(flat) > 0.0:
		aim = flat.lerp(travel.normalized(), 0.45).normalized()
	_heading = _heading.slerp(aim, 1.0 - exp(-7.0 * dt)).normalized() if _heading.dot(aim) > -0.98 else aim
	_pull = lerpf(_pull, clampf(accel * 0.045, -0.5, 0.6), 1.0 - exp(-3.5 * dt))
	_height = lerpf(_height, xf.origin.y, 1.0 - exp(-14.0 * dt))
	var dir := -_heading if look_back else _heading
	var back := car.spec.size.z * 0.5 + (2.45 if bike else 3.1) + _pull + clampf(speed / 90.0, 0.0, 1.0) * 0.5
	var target := Vector3(xf.origin.x, _height, xf.origin.z)
	var eye := target - dir * back + Vector3.UP * (car.spec.size.y * 0.55 + 0.75)
	var ray := PhysicsRayQueryParameters3D.create(target + Vector3.UP * 0.8, eye, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit: eye = hit.position + hit.normal * 0.25
	global_position = eye + jolt
	look_at(target + dir * 3.0 + Vector3.UP * (car.spec.size.y * 0.42), Vector3.UP)
	_bank = lerpf(_bank, (car as Bike).lean * (-0.16 if look_back else 0.16) if bike and not (car as Bike).crashed else 0.0, 1.0 - exp(-4.0 * dt))
	rotate_object_local(Vector3.BACK, -_bank)      # follows a leaning bike a little
	fov = lerpf(50.0, 68.0, pow(clampf(speed / 90.0, 0.0, 1.0), 0.8))

func _free(dt: float, xf: Transform3D) -> void:
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.12: orbit(stick * dt * 520.0)
	var flat := (-xf.basis.z * Vector3(1, 0, 1)).normalized()
	_heading = _heading.slerp(flat, 1.0 - exp(-6.0 * dt)).normalized() if _heading.dot(flat) > -0.98 else flat
	_turn_now = _turn_now.lerp(_turn, 1.0 - exp(-14.0 * dt))
	_gap_now = lerpf(_gap_now, _gap, 1.0 - exp(-10.0 * dt))
	var size := car.spec.size
	var middle := xf * Vector3(0, size.y * 0.5 - car.spec.cg_height, -car.spec.body_ahead)
	var way := Basis.looking_at(_heading, Vector3.UP) * (Basis(Vector3.UP, _turn_now.x) * Basis(Vector3.RIGHT, -_turn_now.y) * Vector3.BACK)
	var local := (xf.basis.inverse() * way).abs()        # how far the bodywork reaches this way
	var edge := minf(size.x * 0.5 / maxf(local.x, 0.001), minf(size.y * 0.5 / maxf(local.y, 0.001), size.z * 0.5 / maxf(local.z, 0.001)))
	var eye := middle + way * (edge + _gap_now)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(middle, eye, 1))
	if hit: eye = hit.position + hit.normal * 0.2
	near = 0.05
	fov = 46.0
	global_position = eye
	look_at(middle, Vector3.UP if absf(way.y) < 0.999 else _heading)
