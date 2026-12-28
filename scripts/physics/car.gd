class_name Car
extends RigidBody3D
## A car. The body origin is its centre of gravity; forward is -Z.
## Controls are set from outside (player or AI); sound, camera and HUD only read state.

class Wheel:
	var local := Vector3.ZERO     # wheel centre at rest
	var front := false
	var radius := 0.34
	var share := 0.0              # share of drive torque
	var omega := 0.0
	var angle := 0.0              # rolling angle, for the visual
	var steer := 0.0
	var compression := 0.0        # from rest, + is up
	var load := 0.0
	var contact := false
	var point := Vector3.ZERO
	var normal := Vector3.UP
	var surface: StringName = &"tarmac"
	var surf: Dictionary = {}
	var slip := 0.0               # 1 = at the grip limit
	var slip_speed := 0.0         # m/s the tread slides over the ground
	var defl_x := 0.0
	var defl_y := 0.0
	var abs_mod := 1.0
	var esc_brake := 0.0
	var temp := TireModel.AIR     # tread, degrees
	# per-tick work values
	var fwd := Vector3.ZERO
	var side := Vector3.ZERO
	var vx := 0.0
	var vy := 0.0
	var fx := 0.0
	var fy := 0.0

const SUBSTEPS := 8
const RELAX_X := 0.35
const RELAX_Y := 0.45
const LOW_SPEED_DAMP := 0.09
const G := 9.8
const MOLTEN := 0.7          # grip of a tyre that spins on its own melted rubber

@export var spec_id: StringName = &"supercar"
var spec: CarSpec
var powertrain: Powertrain
var wheels: Array[Wheel] = []

# controls
var throttle := 0.0
var brake := 0.0
var steer := 0.0       # -1 left .. 1 right
var handbrake := 0.0
var abs_on := true
var tc_on := true
var esc_on := true

# state
var burnout := false        # front wheels held, rear ones spinning, see _burnout()
var speed_mps := 0.0        # along the car
var drive_throttle := 0.0   # after reverse swap and traction control
var body_slip := 0.0        # angle between heading and travel
var impact := 0.0           # strongest hit this tick, m/s
var touch_at := Vector3.ZERO  # where the body touches something
var touch_on := &"tarmac"     # what it touches there
var scrape := 0.0           # how fast it slides along it, m/s
var _tc := 1.0
var _time := 0.0
var _last_velocity := Vector3.ZERO

func _ready() -> void:
	_setup()

func _setup() -> void:
	if powertrain != null:
		return
	if spec == null:
		spec = CarSpec.make(spec_id)
	powertrain = Powertrain.new(spec)
	mass = spec.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	var a := spec.wheelbase * (1.0 - spec.front_weight)
	var b := spec.wheelbase * spec.front_weight
	inertia = Vector3(mass * a * b * 0.95, mass * a * b, mass * 0.34)
	can_sleep = false
	continuous_cd = true
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.02
	collision_layer = 2
	collision_mask = 1 | 2
	contact_monitor = true
	max_contacts_reported = 4
	var mat := PhysicsMaterial.new()
	mat.friction = 0.35
	mat.bounce = 0.05
	physics_material_override = mat
	_add_body_shapes()
	for i in spec.wheel_count():
		var w := Wheel.new()
		w.front = i < spec.abreast()
		w.radius = spec.front_radius if w.front and spec.front_radius > 0.0 else spec.wheel_radius
		var x := 0.0 if spec.bike else spec.track * 0.5 * (-1.0 if i % 2 == 0 else 1.0)
		w.local = Vector3(x, w.radius - spec.cg_height, -a if w.front else b + (i / spec.abreast() - 1 - (spec.rear_axles - 1) * 0.5) * spec.axle_gap)
		w.surf = Surfaces.get_surface(&"tarmac")
		wheels.append(w)

func _add_body_shapes() -> void:
	var bottom := spec.ground_clearance - spec.cg_height
	var top := spec.size.y - spec.cg_height
	var waist := lerpf(bottom, top, 0.6)
	var lower := BoxShape3D.new()
	lower.size = Vector3(spec.size.x * 0.96, waist - bottom, spec.size.z * 0.98)
	var upper := BoxShape3D.new()
	upper.size = Vector3(spec.size.x * 0.72, top - waist, spec.size.z * 0.42)
	for pair in [[lower, (waist + bottom) * 0.5], [upper, (waist + top) * 0.5]]:
		var c := CollisionShape3D.new()
		c.shape = pair[0]
		c.position = Vector3(0, pair[1], -spec.body_ahead)
		add_child(c)

## Puts the car at rest with its wheels on xform.origin.
func reset_to(xform: Transform3D) -> void:
	_setup()
	var up := xform.basis.y.normalized()
	global_transform = Transform3D(xform.basis.orthonormalized(), xform.origin + up * (spec.cg_height + 0.02))
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	for w in wheels:
		w.omega = 0.0
		w.defl_x = 0.0
		w.defl_y = 0.0
		w.temp = TireModel.AIR
	burnout = false
	powertrain.hold = false
	powertrain.gear = 1
	powertrain.shifting = 0.0
	powertrain.omega_e = spec.idle_rpm / Powertrain.RPM
	reset_physics_interpolation()

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	scrape = 0.0
	if state.get_contact_count() > 0:
		touch_at = state.get_contact_local_position(0)
		var other := state.get_contact_collider_object(0)
		touch_on = surface_of(other, touch_at) if other else &"tarmac"
		var n := state.get_contact_local_normal(0)
		var v := state.linear_velocity
		scrape = (v - n * v.dot(n)).length()

func _physics_process(dt: float) -> void:
	_time += dt
	var xf := global_transform
	var up := xf.basis.y
	var forward := -xf.basis.z
	speed_mps = linear_velocity.dot(forward)
	impact = 0.0
	if get_contact_count() > 0:
		impact = (linear_velocity - _last_velocity).length()
	_last_velocity = linear_velocity
	var flat := linear_velocity - up * linear_velocity.dot(up)
	body_slip = atan2(flat.dot(xf.basis.x), maxf(absf(speed_mps), 0.01)) if flat.length() > 2.0 else 0.0

	_burnout()
	# In reverse the pedals swap, as in most driving games.
	powertrain.update_gearbox(dt, throttle, brake, speed_mps)
	var gas := throttle
	var stop := brake
	if powertrain.gear < 0 and not burnout:
		gas = brake
		stop = throttle
	if spec.limited_kmh > 0.0:
		gas = minf(gas, clampf((spec.limited_kmh / 3.6 - speed_mps) * 0.5, 0.0, 1.0))

	_suspension(xf, up)
	_steering(forward)
	_stability(dt)
	if not burnout and absf(speed_mps) > 1.5: gas *= 1.0 - stop      # both pedals while driving: the brake wins, as in real cars
	gas *= _traction_control(dt)
	drive_throttle = gas
	_wheels(dt, gas, stop)
	_apply_forces(xf, up, forward)

## Gas and brake together at a standstill: the brakes hold only the front wheels, the engine drives only the rear ones.
func _burnout() -> void:
	var held := minf(throttle, brake)
	if burnout: burnout = held > 0.3 and absf(speed_mps) < 6.0
	else: burnout = held > 0.6 and absf(speed_mps) < 1.5
	powertrain.hold = burnout

func _suspension(xf: Transform3D, up: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	query.exclude = [get_rid()]
	for w in wheels:
		var share := _split(w, spec.front_weight)
		var corner := spec.mass * share * 0.5
		var hz := spec.ride_hz.x if w.front else spec.ride_hz.y
		var k := corner * pow(TAU * hz, 2.0)
		var droop := G * corner / k + 0.02
		var start := xf * (w.local + Vector3.UP * (spec.bump_travel + 0.25))
		var reach := 0.25 + spec.bump_travel + droop + spec.wheel_radius
		query.from = start
		query.to = start - up * reach
		var hit := space.intersect_ray(query)
		w.contact = false
		w.load = 0.0
		if hit.is_empty() or up.dot(hit.normal) < 0.2:
			w.compression = maxf(w.compression - 0.03, -droop)
			continue
		w.contact = true
		w.point = hit.position
		w.normal = hit.normal
		var ground := surface_of(hit.collider, hit.position)
		w.surface = Surfaces.under(ground, w.point)
		w.surf = Surfaces.grip(ground, w.point)
		var x := 0.25 + spec.bump_travel + spec.wheel_radius - start.distance_to(hit.position)
		var rough: float = w.surf.rough
		if rough > 0.0:
			x += rough * (sin(w.point.x * 3.1) * cos(w.point.z * 2.7) + 0.5 * sin(w.point.x * 7.3 + w.point.z * 5.9))
		w.compression = minf(x, spec.bump_travel + 0.05)
		var v := linear_velocity + angular_velocity.cross(w.point - xf.origin)
		var closing := -v.dot(w.normal)
		var critical := 2.0 * sqrt(k * corner)
		var force := G * corner + k * x + critical * (spec.damping.x if closing > 0.0 else spec.damping.y) * closing
		var over := x - spec.bump_travel * 0.75
		if over > 0.0:
			force += k * 7.0 * over
		w.load = maxf(0.0, force)
	for i in range(0, wheels.size(), 2):
		var l := wheels[i]
		var r := wheels[i + 1]
		var bar := (spec.arb.x if i == 0 else spec.arb.y) * (l.compression - r.compression)
		if l.contact: l.load = maxf(0.0, l.load + bar)
		if r.contact: r.load = maxf(0.0, r.load - bar)
	var most := spec.mass * G * 2.5
	for w in wheels: w.load = minf(w.load, most)

## This wheel's axle's part of something of which the front axle takes `front` and the rear ones share the rest.
func _split(w: Wheel, front: float) -> float:
	return front if w.front else (1.0 - front) / spec.rear_axles

## Ground kind under a point: land maps answer per point, everything else has one kind.
static func surface_of(body: Object, at: Vector3) -> StringName:
	return body.surface_at(at) if body.has_method(&"surface_at") else body.get_meta(&"surface", &"tarmac")

func _steering(_forward: Vector3) -> void:
	# The faster the car, the less lock is useful: enough to reach the grip limit, not more.
	var v := maxf(absf(speed_mps), 1.0)
	var surf: Dictionary = wheels[0].surf
	var mu: float = surf.mu * spec.tire_mu
	var useful: float = atan(spec.wheelbase * mu * G / (v * v)) + surf.peak_a * 0.9
	var angle := steer * minf(spec.steer_lock, useful)
	# Gentle self-centring towards the direction of travel makes slides catchable.
	if speed_mps > 5.0:
		angle += clampf(body_slip, -0.6, 0.6) * 0.55 * smoothstep(0.06, 0.2, absf(body_slip))
	angle = clampf(angle, -spec.steer_lock, spec.steer_lock)
	for w in wheels:
		w.steer = angle if w.front else 0.0

func _stability(_dt: float) -> void:
	for w in wheels: w.esc_brake = 0.0
	if not esc_on or speed_mps < 8.0 or handbrake > 0.1:
		return
	var ideal := speed_mps * tan(wheels[0].steer) / (spec.wheelbase * (1.0 + speed_mps * speed_mps / 900.0))
	var most: float = wheels[0].surf.mu * spec.tire_mu * G / speed_mps
	ideal = clampf(ideal, -most, most)
	var yaw := -angular_velocity.dot(global_basis.y)   # + is turning right
	var excess := yaw - ideal
	if absf(yaw) > absf(ideal) and absf(excess) > 0.12 and absf(body_slip) > 0.07:
		# turning too much: brake the outer front wheel
		var outer := wheels[0] if yaw > 0.0 else wheels[1]
		outer.esc_brake = minf(absf(excess) * 5000.0, 2200.0)

func _traction_control(dt: float) -> float:
	var worst := 0.0
	for w in wheels:
		if w.share > 0.0 and w.contact:
			var slide := absf(w.omega * w.radius) - absf(w.vx) - 0.25
			worst = maxf(worst, slide / maxf(absf(w.vx), 3.0) / w.surf.peak_k)
	var want := clampf(1.0 - (worst - 0.9) * 1.1, 0.08, 1.0) if tc_on and not burnout else 1.0
	_tc += (want - _tc) * minf(1.0, dt * (45.0 if want < _tc else 14.0))
	powertrain.bite = _tc
	return _tc

func _wheels(dt: float, gas: float, stop: float) -> void:
	var h := dt / SUBSTEPS
	var each := 1.0 / spec.abreast()
	var inv_i := 1.0 / spec.wheel_inertia
	var origin := global_position
	var side_axis := global_basis.x
	var brakes: Array[float] = []
	brakes.resize(wheels.size())
	var inv_shaft := 0.0
	for i in wheels.size():
		var w := wheels[i]
		w.fx = 0.0
		w.fy = 0.0
		w.share = _split(w, 0.0 if burnout else spec.front_drive) * each
		inv_shaft += w.share * w.share * inv_i
		if w.contact:
			var side := side_axis.rotated(global_basis.y, -w.steer)
			w.side = (side - w.normal * side.dot(w.normal)).normalized()
			w.fwd = w.normal.cross(w.side)
			var v := linear_velocity + angular_velocity.cross(w.point - origin)
			w.vx = v.dot(w.fwd)
			w.vy = v.dot(w.side)
		else:
			w.vx = speed_mps
			w.vy = 0.0
		if abs_on and stop > 0.0 and w.contact and absf(w.vx) > 2.0:
			var locking := (absf(w.vx) - absf(w.omega) * w.radius) / absf(w.vx) / float(w.surf.peak_k)
			w.abs_mod = clampf(w.abs_mod + (-dt * 28.0 if locking > 1.1 else dt * 9.0), 0.08, 1.0)
		else:
			w.abs_mod = 1.0
		brakes[i] = stop * spec.brake_torque * _split(w, spec.brake_front) * each * w.abs_mod + w.esc_brake
		if burnout: brakes[i] = spec.brake_torque if w.front else 0.0
		if not w.front:
			brakes[i] += handbrake * spec.handbrake_torque * each / spec.rear_axles
	var centre := 0.0 if burnout else spec.diff_lock.z + spec.front_on_demand * gas
	for s in SUBSTEPS:
		var shaft := 0.0
		for w in wheels: shaft += w.share * w.omega
		var open_clutch := handbrake > 0.3
		var torque := powertrain.step(h, gas, shaft, inv_shaft) if not open_clutch else _idle_step(h, gas)
		for w in wheels: w.omega += h * w.share * torque * inv_i
		if not spec.bike:
			_lock(wheels[0], wheels[1], spec.diff_lock.x, h, inv_i)
			for k in range(2, wheels.size(), 2): _lock(wheels[k], wheels[k + 1], spec.diff_lock.y, h, inv_i)
		if centre > 0.0 and not open_clutch:
			for k in spec.rear_axles: _couple(k * 2, centre, h, inv_i)
		for i in wheels.size():
			var w := wheels[i]
			var fx := 0.0
			if w.contact and w.load > 0.0:
				var sx := w.omega * w.radius - w.vx
				var av := absf(w.vx)
				w.defl_x = clampf((w.defl_x + h * sx) / (1.0 + h * av / RELAX_X), -RELAX_X * 1.5, RELAX_X * 1.5)
				w.defl_y = clampf((w.defl_y - h * w.vy) / (1.0 + h * av / RELAX_Y), -RELAX_Y * 1.5, RELAX_Y * 1.5)
				# extra damping near standstill, where the tyre behaves like a spring
				var damp := LOW_SPEED_DAMP * maxf(0.0, 1.0 - av / 4.0)
				var f := TireModel.force(w.defl_x / RELAX_X + damp * sx, w.defl_y / RELAX_Y - damp * w.vy, w.load, spec, w.surf)
				if not w.front:
					f *= spec.rear_grip * (MOLTEN if burnout else 1.0)
				f *= TireModel.warmth(w.temp)
				fx = f.x
				w.fx += f.x
				w.fy += f.y
			else:
				w.defl_x = 0.0
				w.defl_y = 0.0
			w.omega -= h * w.radius * fx * inv_i
			var bite := brakes[i] * h * inv_i
			w.omega = 0.0 if absf(w.omega) <= bite else w.omega - signf(w.omega) * bite
	for w in wheels:
		w.fx /= SUBSTEPS
		w.fy /= SUBSTEPS
		w.angle = fposmod(w.angle + w.omega * dt, TAU)
		w.slip_speed = Vector2(w.omega * w.radius - w.vx, w.vy).length() if w.contact else 0.0
		w.temp = TireModel.heated(w.temp, Vector2(w.fx, w.fy).length(), w.slip_speed, absf(speed_mps), dt, w.surf.cool)
		w.slip = Vector2(w.defl_x / RELAX_X / w.surf.peak_k, w.defl_y / RELAX_Y / w.surf.peak_a).length() if w.contact else 0.0

func _idle_step(h: float, gas: float) -> float:
	powertrain.step(h, gas, 0.0, 1e9)   # the clutch is down while the handbrake is pulled
	return 0.0

func _lock(a: Wheel, b: Wheel, capacity: float, h: float, inv_i: float) -> void:
	if capacity <= 0.0:
		return
	var t := clampf((a.omega - b.omega) / (2.0 * h * inv_i), -capacity, capacity) * h * inv_i
	a.omega -= t
	b.omega += t

## Holds the axle whose first wheel is number i and the one behind it at the same speed, as far as the capacity goes.
func _couple(i: int, capacity: float, h: float, inv_i: float) -> void:
	var gap := (wheels[i].omega + wheels[i + 1].omega - wheels[i + 2].omega - wheels[i + 3].omega) * 0.5
	var c := clampf(gap / (h * inv_i), -capacity, capacity) * 0.5 * h * inv_i
	wheels[i].omega -= c
	wheels[i + 1].omega -= c
	wheels[i + 2].omega += c
	wheels[i + 3].omega += c

## Everything the ground does to the car at this wheel.
func push_of(w: Wheel) -> Vector3:
	return w.normal * w.load + w.fwd * (w.fx - float(w.surf.rolling) * w.load * tanh(w.vx * 2.0) - float(w.surf.drag) * w.vx) + w.side * w.fy

func _apply_forces(xf: Transform3D, up: Vector3, forward: Vector3) -> void:
	for w in wheels:
		if not w.contact:
			continue
		apply_force(push_of(w), w.point - xf.origin)
	var v := linear_velocity.length()
	apply_central_force(-linear_velocity * v * 0.5 * 1.2 * spec.drag_area)
	if spec.lift_area > 0.0:
		var push := -up * 0.5 * 1.2 * spec.lift_area * speed_mps * speed_mps
		apply_force(push * spec.aero_front, forward * spec.wheelbase * (1.0 - spec.front_weight))
		apply_force(push * (1.0 - spec.aero_front), -forward * spec.wheelbase * spec.front_weight)
