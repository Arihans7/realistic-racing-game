class_name Bike
extends Car
## A motorbike with its rider. It really leans: in a steady bend the lean carries itself, and getting there is the
## rider's work, done here as a turning force about the long axis. The steering follows the lean, as on a real bike.
## wheels[0] is the front one, wheels[1] the rear one.

signal fell                   # the rider comes off
signal remounted
const FALL_HIT := 5.0         # m/s lost at once that throw the rider off
const FALL_LEAN := 1.22       # radians
const FALL_PITCH := 1.15
const FALL_SLIDE := 0.85      # radians the bike may stand across its way
const EXTRA := 1.10           # wide tyres need a little more lean than a thin wheel would
const TIGHTEST := 3.4         # metres, the smallest turning circle's radius
const COUNTER := 0.022        # radians the bars turn the other way per rad/s of tipping in
const UPRIGHT_DRAG := 0.13    # m2 more in the wind when the rider sits up instead of lying on the tank
const WALK := 1.3             # m/s, pushed backwards by foot

var lean := 0.0               # radians, + is to the right
var pitch := 0.0              # against the road, + is front wheel up
var pitch_rate := 0.0
var crashed := false
var _before := Vector3.ZERO     # how fast it was just before a crash
var aim := 0.0                # the lean the rider is going for
var bend := 0.0               # the turning rate that belongs to the lean, rad/s, + is to the right
var _road := Vector3.UP       # the road's upward direction under the bike
var _aside := 0.0             # radians the rear wheel runs beside its track, more than the bend needs, + is to the right
var _pull := 0.0              # braking or driving force per kg, evened out, m/s2
var _veer := 0.0              # radians turned off the line while pulling away
var _wash := 0.0              # how long the front tyre has been sliding away
var _lift := 1.0              # what the wheelie control leaves of the throttle
var _ease := 1.0              # what the bend leaves of the throttle
var _dive := 1.0              # what the stoppie control leaves of the brakes
var tuck := 0.0               # 1: the rider lies flat behind the screen
var shake := 0.0              # how far the bars are shaking, radians
var _shake_at := 0.0
var _front_up := 0.0          # how long the front wheel has been off the road
var _slid := 0.0              # how far the rear tyre has broken away in this slide, radians
var _tip := 0.0               # how fast the rider lets the bike lean over now, rad/s
var _spare: Array[CollisionShape3D] = []      # parts that only touch the ground lying down

func _setup() -> void:
	if powertrain != null: return
	super()
	inertia = Vector3(mass * 0.17, mass * 0.125, mass * 0.085)
	angular_damp = 0.0

func _add_body_shapes() -> void:
	var trunk := CapsuleShape3D.new()
	trunk.radius = 0.21
	trunk.height = spec.size.z * 0.86
	_part(trunk, Vector3(0, 0.62 - spec.cg_height, 0), true)
	for z in [-0.72, 0.72]:
		var wheel := CylinderShape3D.new()
		wheel.radius = 0.29
		wheel.height = 0.12
		_spare.append(_part(wheel, Vector3(0, 0.31 - spec.cg_height, z), true))
	var bars := BoxShape3D.new()
	bars.size = Vector3(0.72, 0.10, 0.16)
	_spare.append(_part(bars, Vector3(0, 0.88 - spec.cg_height, -0.42), false))
	for c in _spare: c.disabled = true

func _part(shape: Shape3D, at: Vector3, along: bool) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	c.shape = shape
	c.position = at
	if shape is CapsuleShape3D: c.rotation.x = PI / 2
	elif along: c.rotation.z = PI / 2
	add_child(c)
	return c

func reset_to(xform: Transform3D) -> void:
	super(xform)
	aim = 0.0
	lean = 0.0
	pitch = 0.0
	pitch_rate = 0.0
	_pull = 0.0
	_aside = 0.0
	_wash = 0.0
	_veer = 0.0
	_lift = 1.0
	_ease = 1.0
	_dive = 1.0
	tuck = 0.0
	shake = 0.0
	_front_up = 0.0
	_slid = 0.0
	_tip = 0.0
	angular_damp = 0.0
	for c in _spare: c.disabled = true
	if crashed:
		crashed = false
		remounted.emit()

func fall() -> void:
	if crashed: return
	crashed = true
	angular_damp = 0.8
	for c in _spare: c.set_deferred(&"disabled", false)
	angular_velocity -= global_basis.z * (signf(lean) if absf(lean) > 0.05 else [-1.0, 1.0].pick_random()) * 3.0      # it falls over, never stays standing
	fell.emit()

func _physics_process(dt: float) -> void:
	if not crashed: _before = _last_velocity
	var side := global_basis.x
	lean = atan2(-side.y, Vector2(side.x, side.z).length())
	_road = (wheels[0].normal + wheels[1].normal).normalized() if wheels[0].contact and wheels[1].contact else Vector3.UP
	var before := pitch
	pitch = asin(clampf(-global_basis.z.dot(_road), -1.0, 1.0)) if global_basis.y.y > 0.0 else PI / 2
	pitch_rate = lerpf(pitch_rate, (pitch - before) / dt, 0.35)
	if crashed:
		throttle = 0.0
		brake = 0.0
		steer = 0.0
	super(dt)
	if crashed: return
	_unrest(dt)
	if crashed: return
	_wash = _wash + dt if wheels[0].contact and wheels[0].slip > 2.6 and speed_mps > 9.0 else 0.0
	if impact > FALL_HIT or absf(lean) > FALL_LEAN or absf(pitch) > FALL_PITCH or _wash > 0.35 or (absf(body_slip) > FALL_SLIDE and linear_velocity.length() > 7.0): fall()

## What goes wrong at the edge: bars that shake when the front wheel lands, and the highside.
func _unrest(dt: float) -> void:
	var v := absf(speed_mps)
	var fast := smoothstep(35.0, 75.0, v)
	tuck = move_toward(tuck, smoothstep(24.0, 52.0, v) * (0.35 + 0.65 * throttle) * (1.0 - smoothstep(0.35, 0.75, absf(lean)) * 0.75) * (1.0 - brake), dt * 2.5)
	if wheels[0].contact:
		if _front_up > 0.12 and v > 12.0: shake = maxf(shake, clampf(_front_up * 0.06, 0.012, 0.045) * lerpf(0.7, 1.0, fast))
		_front_up = 0.0
	else: _front_up += dt
	shake *= exp(-dt * 4.0)      # the steering damper
	if shake < 0.0005: shake = 0.0
	_shake_at = fmod(_shake_at + dt * TAU * 7.5, TAU)
	# without the control the rear tyre slides under power; if it bites again far out of line, it throws the bike over
	var sliding := wheels[1].contact and wheels[1].slip > 1.35 and v > 8.0
	if sliding and absf(lean) > 0.35: _slid = maxf(_slid, absf(_aside))
	elif _slid > 0.0:
		if not tc_on and _slid > 0.16 and wheels[1].contact and absf(lean) > 0.25:
			var bite := clampf((_slid - 0.16) / 0.20, 0.0, 1.0)
			angular_velocity += global_basis.z * signf(lean) * (1.0 + 3.5 * bite)
			shake = maxf(shake, 0.03)
			if bite >= 1.0:
				linear_velocity += Vector3.UP * 1.8
				_slid = 0.0
				fall()
		_slid = 0.0

## The wheels of a leaning bike touch the road beside their middle, on the round of the tread.
func _suspension(xf: Transform3D, up: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	query.exclude = [get_rid()]
	for i in 2:
		var w := wheels[i]
		var corner := spec.mass * _split(w, spec.front_weight)
		var k := corner * pow(TAU * (spec.ride_hz.x if w.front else spec.ride_hz.y), 2.0)
		var droop := G * corner / k + 0.02
		var rest := xf * w.local
		query.from = rest + Vector3.UP * 0.55
		query.to = rest + Vector3.DOWN * (w.radius + droop + 0.25)
		var hit := {} if crashed else space.intersect_ray(query)
		w.contact = false
		w.load = 0.0
		if hit.is_empty() or up.dot(hit.normal) < 0.15:
			w.compression = maxf(w.compression - 0.012, -droop)
			continue
		var n: Vector3 = hit.normal
		var tilt := clampf(xf.basis.x.dot(n), -0.98, 0.98)
		var crown := spec.crown.x if w.front else spec.crown.y
		var need := crown + (w.radius - crown) * sqrt(1.0 - tilt * tilt)      # how high the hub stands over the road
		var ground := surface_of(hit.collider, hit.position)
		w.surf = Surfaces.grip(ground, hit.position)
		w.surface = Surfaces.under(ground, hit.position)
		var rough: float = w.surf.rough
		if rough > 0.0: need += rough * (sin(hit.position.x * 3.1) * cos(hit.position.z * 2.7) + 0.5 * sin(hit.position.x * 7.3 + hit.position.z * 5.9))
		var x: float = (need - (rest - hit.position).dot(n)) / maxf(up.dot(n), 0.3)
		if x < -droop:
			w.compression = maxf(w.compression - 0.012, -droop)
			continue
		w.contact = true
		w.compression = minf(x, spec.bump_travel + 0.05)
		w.normal = n
		w.point = rest + up * w.compression - (n - xf.basis.x * tilt).normalized() * (w.radius - crown) - n * crown
		var closing := -(linear_velocity + angular_velocity.cross(w.point - xf.origin)).dot(n)
		var critical := 2.0 * sqrt(k * corner)
		var force := G * corner + k * x + critical * (spec.damping.x if closing > 0.0 else spec.damping.y) * closing
		var over := x - spec.bump_travel * 0.75
		if over > 0.0: force += k * 7.0 * over
		w.load = clampf(force * up.dot(n), 0.0, spec.mass * G * 2.5)

## Sideways grip the rider dares to use now, m/s2.
func _reach(v: float) -> float:
	var mu: float = minf(wheels[0].surf.mu, wheels[1].surf.mu) * spec.tire_mu * (spec.loose_grip if wheels[0].surf.loose else 1.0) * G
	if esc_on:       # what braking takes is missing for the bend; the engine has to give way instead, see _traction_control
		var used := minf(_pull, 0.0)
		mu = sqrt(maxf(mu * mu - used * used, mu * mu * 0.25)) * (0.80 if wheels[0].surf.loose else 0.91)
	return minf(mu, v * v / TIGHTEST)

## Slip angle a tyre needs for the sideways pull of a steady bend, radians (the tyre curve backwards).
func _slip_for(pull: float, w: Wheel) -> float:
	var most: float = spec.tire_mu * w.surf.mu * (spec.loose_grip if w.surf.loose else 1.0) * (1.0 if w.front else spec.rear_grip) * G
	var c: float = w.surf.shape
	return signf(pull) * tan(asin(minf(absf(pull) / most, 0.98)) / c) / tan(PI / (2.0 * c)) * float(w.surf.peak_a)

func _steering(_forward: Vector3) -> void:
	var v := maxf(absf(speed_mps), 0.5)
	var want := atan(steer * _reach(v) / G) * EXTRA
	if v < 1.2 and absf(steer) < 0.05 and throttle < 0.05: want = -0.080        # stands on the left foot, upright before it pulls away
	var dt := get_physics_process_delta_time()
	_pull += ((wheels[0].fx + wheels[1].fx) / spec.mass - _pull) * minf(1.0, dt * 6.0)
	var quick := lerpf(3.0, 1.5, clampf(v / 80.0, 0.0, 1.0)) * (1.35 if want * aim < 0.0 or absf(want) < absf(aim) else 1.0)
	# a bike has to be tipped in: it starts gently, falls into the bend and settles
	_tip = move_toward(_tip, clampf((want - aim) * 7.0, -quick, quick), quick * 9.0 * dt)
	aim += _tip * dt
	# the bend that this lean carries, and the angle of the front wheel for it
	bend = G * tan(clampf(lean / EXTRA, -1.2, 1.2)) / v if v > 4.0 else steer * v / TIGHTEST
	# measured on the road, not in the leaning bike
	var ahead := (-global_basis.z).slide(_road).normalized()
	var right := ahead.cross(_road)
	var yaw := -angular_velocity.dot(_road)
	var tail := linear_velocity + angular_velocity.cross(global_basis * wheels[1].local)
	_aside = clampf(atan2(tail.dot(right), v) + _slip_for(bend * v, wheels[1]), -0.5, 0.5)
	# the front wheel trails into the way it travels, plus the slip it needs itself
	var angle := atan(spec.wheelbase * bend / v) + _slip_for(bend * v, wheels[0]) - _slip_for(bend * v, wheels[1]) + _aside * 1.1 + clampf((bend - yaw) * 0.10, -0.06, 0.06)
	var slow := clampf((v - 2.0) / 4.0, 0.0, 1.0)
	angle -= angular_velocity.dot(ahead) * COUNTER * smoothstep(6.0, 16.0, v)       # countersteering: bars left, bike falls right
	angle += sin(_shake_at) * shake
	angle = lerpf(steer * atan(spec.wheelbase / TIGHTEST), angle, slow)
	if v > 3.0 and wheels[0].contact:       # never beyond the angle at which the front tyre grips best
		var moving := linear_velocity + angular_velocity.cross(wheels[0].point - global_position)
		var heading := atan2(moving.dot(right), maxf(moving.dot(ahead), 0.5))
		var most: float = wheels[0].surf.peak_a * 0.95
		angle = clampf(angle, heading - most, heading + most)
	angle = clampf(atan(tan(angle) * cos(lean)), -spec.steer_lock, spec.steer_lock)      # a leaning front wheel turns its track further than the bars
	wheels[0].steer += (angle - wheels[0].steer) * minf(1.0, dt * 30.0)
	wheels[1].steer = 0.0

func _stability(_dt: float) -> void:
	pass         # the rider keeps the balance, see _apply_forces

## Traction control, and with it the wheelie control: the front wheel may rise a little, not more.
func _traction_control(dt: float) -> float:
	var slip := super(dt)
	var most := 0.05 if tc_on else 9.0
	var want := clampf(1.0 - (pitch + pitch_rate * 0.20 - most) * 7.0, 0.0, 1.0) if not burnout else 1.0
	_lift += (want - _lift) * minf(1.0, dt * (60.0 if want < _lift else 7.0))
	if powertrain.gear < 0: slip = minf(slip, clampf(WALK + speed_mps, 0.0, 1.0))      # there is no reverse gear, the rider walks
	# on a modern bike the lean decides how much power there is: the bend comes first
	var left := 1.0
	if esc_on and not burnout and speed_mps > 4.0:
		var mu: float = wheels[1].surf.mu * spec.tire_mu * (spec.loose_grip if wheels[1].surf.loose else 1.0) * G
		var bent := G * tan(clampf(maxf(absf(lean), absf(aim)) / EXTRA, 0.0, 1.2))
		var spare := maxf(sqrt(maxf(mu * mu - bent * bent, 0.0)) * lerpf(2.0, 0.8, clampf(bent / mu * 5.0, 0.0, 1.0)), mu * 0.10)      # upright it leaves the engine alone
		left = clampf(spare / maxf(_pull / maxf(_ease, 0.1), 0.1), 0.0, 1.0)
	_ease += (left - _ease) * minf(1.0, dt * (30.0 if left < _ease else 4.0))
	return slip * _lift * _ease

func _wheels(dt: float, gas: float, stop: float) -> void:
	var want := 1.0
	if abs_on and stop > 0.0 and speed_mps > 2.0:       # the rear wheel stays on the road
		want = minf(clampf(1.0 + (pitch + pitch_rate * 0.16 + 0.075) * 8.0, 0.12, 1.0), 0.4 + wheels[1].load / (mass * 2.0))
	_dive += (want - _dive) * minf(1.0, dt * (60.0 if want < _dive else 12.0))
	if gas < 0.03 and stop < 0.03 and absf(speed_mps) < 0.8: stop = 0.25      # foot down, hand on the brake
	super(dt, gas, stop * _dive)

func _apply_forces(xf: Transform3D, up: Vector3, forward: Vector3) -> void:
	super(xf, up, forward)
	if crashed: return
	apply_central_force(-linear_velocity * linear_velocity.length() * 0.6 * UPRIGHT_DRAG * (1.0 - tuck))      # sitting up is a brake at speed
	var given := 0.0                # what the tyres already do about the long axis
	for w in wheels:
		if w.contact: given += (w.point - xf.origin).cross(push_of(w)).dot(forward)
	var rate := angular_velocity.dot(forward)
	var want := (aim - lean) * 90.0 - rate * 17.0
	var rider := inertia.z * want - given
	apply_torque(forward * clampf(rider, -mass * 9.0, mass * 9.0))
	# the rider's weight steadies the bike, more so with the front wheel in the air
	if speed_mps > 3.0 and handbrake < 0.1:
		var light := 1.0 - clampf(wheels[1].load / (mass * G * 0.35), 0.0, 1.0)      # what an unloaded rear tyre no longer holds
		var skill := 1.0 if esc_on else 0.6
		apply_torque(-_road * inertia.y * skill * ((bend + angular_velocity.dot(_road)) * (3.0 + 11.0 * light) + _aside * (6.0 + 80.0 * light)))
	# pulling away the bike is still coming upright; the rider keeps it on its line
	if throttle > 0.05 and absf(steer) < 0.05 and speed_mps < 10.0 and handbrake < 0.1 and wheels[1].contact:
		var off := -angular_velocity.dot(_road) - bend
		_veer = clampf(_veer + off * get_physics_process_delta_time(), -0.1, 0.1)
		apply_torque(_road * inertia.y * (_veer * 60.0 + off * 12.0))
	else: _veer = 0.0
	if not wheels[0].contact and not wheels[1].contact:      # a jump: keeps the wheels level
		apply_torque(-xf.basis.x * inertia.x * (pitch * 14.0 + pitch_rate * 5.0))
