class_name Powertrain
extends RefCounted
## Engine, turbo, clutch and automatic gearbox. No scene access, so it can be tested alone.

const RPM := 60.0 / TAU

var spec: CarSpec
var omega_e := 0.0        # engine speed, rad/s
var gear := 1             # -1 reverse, 0 neutral, 1..n
var boost := 0.0
var clutch := 0.0         # 0 open, 1 closed
var shifting := 0.0       # seconds left in the current shift
var use_low_range := false
var automatic := true
var bite := 1.0           # traction control also slips the clutch, so the engine keeps its revs
var hold := false         # stay in first: a burnout
var engine_load := 0.0    # -1..1, read by the sound
var fuel_cut := false

var rpm: float:
	get: return omega_e * RPM

var _target_gear := 1
var _since_shift := 10.0
var _hold := 0.0
var _on_limiter := 0.0

func _init(s: CarSpec) -> void:
	spec = s
	omega_e = s.idle_rpm / RPM

func ratio(g: int) -> float:
	if g == 0:
		return 0.0
	var r: float = -spec.gears[0] * 0.95 if g < 0 else spec.gears[g - 1]
	return r * spec.final_drive * (spec.low_range if use_low_range else 1.0)

## Advances the engine by dt. out_speed: speed of the shaft that feeds the differentials (rad/s).
## inv_inertia: 1 / inertia felt at that shaft. Returns the torque put into that shaft.
func step(dt: float, throttle: float, out_speed: float, inv_inertia: float) -> float:
	var r := 0.0 if shifting > 0.0 else ratio(gear)
	var n := rpm
	if n > spec.limiter_rpm:
		fuel_cut = true
	elif n < spec.limiter_rpm - 120.0:
		fuel_cut = false
	var thr := 0.0 if fuel_cut else clampf(throttle, 0.0, 1.0)
	if shifting > 0.0:
		thr = 0.35 if _target_gear < gear else 0.0
	thr = maxf(thr, clampf((spec.idle_rpm * 1.05 - n) / spec.idle_rpm * 5.0, 0.0, 1.0))
	if spec.turbo_share > 0.0:
		var want := thr * clampf((n - spec.idle_rpm) / (spec.limiter_rpm * 0.42 - spec.idle_rpm), 0.0, 1.0)
		if shifting > 0.0: want = boost      # the throttle stays open during a change, so the pressure stays
		boost += (want - boost) * minf(1.0, dt / (spec.turbo_lag if want > boost else 0.2))
	var friction := spec.friction_torque.x + spec.friction_torque.y * omega_e
	var full := spec.torque_at(n) * (1.0 - spec.turbo_share + spec.turbo_share * boost)
	var torque := thr * (full + friction) - friction
	engine_load = torque / spec.torque_at(n)
	omega_e = maxf(0.0, omega_e + dt * torque / spec.engine_inertia)
	if r == 0.0:
		clutch = 0.0
		return 0.0
	# The clutch slips at low speed so the engine can pull away without stalling.
	var input := out_speed * r
	var lock_speed := lerpf(spec.idle_rpm * 1.5, spec.launch_rpm * 0.9, thr) / RPM
	if input >= lock_speed:
		clutch = 1.0
	else:
		clutch = smoothstep(spec.idle_rpm * 1.05, maxf(spec.launch_rpm, spec.idle_rpm * 1.6), rpm)
		clutch *= clutch   # bite late, so the engine can rev up first
	# Impulse that would make both sides turn together, limited by what the clutch can hold.
	var t := (omega_e - input) / (dt * (1.0 / spec.engine_inertia + inv_inertia * r * r))
	var cap := spec.clutch_capacity * clutch * bite
	t = clampf(t, -cap, cap)
	omega_e = maxf(0.0, omega_e - dt * t / spec.engine_inertia)
	return t * r * (spec.efficiency if t > 0.0 else 1.0)

func shift_to(g: int) -> void:
	g = clampi(g, -1, spec.gears.size())
	if g == gear or shifting > 0.0:
		return
	_target_gear = g
	shifting = spec.shift_time
	_since_shift = 0.0

## speed: forward speed in m/s. throttle and brake are the pedals, not yet swapped for reverse.
func update_gearbox(dt: float, throttle: float, brake: float, speed: float) -> void:
	_since_shift += dt
	if shifting > 0.0:
		shifting -= dt
		if shifting <= 0.0:
			shifting = 0.0
			gear = _target_gear
		return
	if hold:
		if gear != 1: shift_to(1)
		return
	if absf(speed) < 1.0:
		if gear >= 0 and brake > 0.1 and throttle < 0.05:
			_hold += dt
			if _hold > 0.2:
				shift_to(-1)
				_hold = 0.0
			return
		if gear <= 0 and throttle > 0.05:
			shift_to(1)
			return
	_hold = 0.0
	if not automatic or gear < 1:
		return
	var up_rpm := spec.limiter_rpm * lerpf(0.42, 0.975, pow(throttle, 1.3))
	var road := absf(speed) / spec.wheel_radius * RPM
	var here := road * ratio(gear)
	_on_limiter = _on_limiter + dt if rpm > spec.limiter_rpm * 0.97 else maxf(0.0, _on_limiter - dt)
	if gear < mini(3, spec.gears.size()) and _on_limiter > 0.8:   # long wheelspin
		_on_limiter = 0.0
		shift_to(gear + 1)
	elif gear < spec.gears.size() and _since_shift > 0.25 and rpm > up_rpm and here > up_rpm * 0.8:
		shift_to(gear + 1)
	elif gear > 1 and _since_shift > (0.35 if here > 0.0 and rpm < here * 1.3 else 1.5):
		var lower := road * ratio(gear - 1)
		if lower < up_rpm * 0.78:
			shift_to(gear - 1)
