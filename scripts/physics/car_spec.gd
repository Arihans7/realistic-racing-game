class_name CarSpec
extends RefCounted
## Everything that makes one car different from another. SI units unless the name says otherwise.

const IDS: Array[StringName] = [&"supercar", &"gt", &"rally", &"offroad"]

var id: StringName
var title := ""
var engine_name := ""
# published figures (design section 5)
var power_hp := 0.0
var zero_to_100 := 0.0
var top_speed_kmh := 0.0
# body
var mass := 1500.0
var wheelbase := 2.65
var track := 1.6
var rear_axles := 1               # with two, wheelbase runs from the front axle to the middle between them
var axle_gap := 0.0              # from one rear axle to the other
var cg_height := 0.5
var front_weight := 0.5
var size := Vector3(1.9, 1.2, 4.5)
var ground_clearance := 0.12
var body_ahead := 0.0            # middle of the body, ahead of the centre of gravity
var eye := Vector3.ZERO          # driver's eye from the centre of gravity; zero: no cockpit
var bonnet := Vector3(0, 0.53, -1.15)     # bonnet camera of cars with a cockpit
var exhaust := Vector3.ZERO      # right-hand tailpipe from the centre of gravity; zero: guessed from the size
var drag_area := 0.7
var lift_area := 0.0            # downforce
var aero_front := 0.45
# wheels
var wheel_radius := 0.34
var wheel_width := 0.27
var wheel_inertia := 1.3
var tire_mu := 1.1
var loose_grip := 1.0
var rear_grip := 1.0             # wider rear tyres
var load_sensitivity := 0.10
var nominal_load := 3700.0
# suspension
var ride_hz := Vector2(2.0, 2.1)     # front, rear
var damping := Vector2(0.45, 0.70)   # bump, rebound (fraction of critical)
var bump_travel := 0.09
var arb := Vector2(20000.0, 16000.0) # front, rear, N/m
# steering and brakes
var steer_lock := 0.60
var brake_torque := 5200.0           # all four wheels together
var brake_front := 0.62
var handbrake_torque := 3200.0
# engine
var idle_rpm := 900.0
var limiter_rpm := 7000.0
var launch_rpm := 3500.0
var torque_curve := PackedVector2Array()
var friction_torque := Vector2(25.0, 0.06) # constant, per rad/s
var engine_inertia := 0.16
var turbo_share := 0.0
var turbo_lag := 0.5
var clutch_capacity := 900.0
# gearbox
var gears := PackedFloat32Array()
var final_drive := 3.7
var low_range := 1.0
var shift_time := 0.2
var efficiency := 0.88
var front_drive := 0.0               # share of torque to the front axle
var diff_lock := Vector3(0, 0, 0)    # locking torque: front, rear, centre
var front_on_demand := 0.0           # torque a clutch sends forward at full throttle, on top of front_drive
var limited_kmh := 0.0               # electronic limiter, 0 = none

func wheel_count() -> int:
	return 2 + rear_axles * 2

func torque_at(rpm: float) -> float:
	var c := torque_curve
	if rpm <= c[0].x:
		return c[0].y
	for i in range(1, c.size()):
		if rpm <= c[i].x:
			return lerpf(c[i - 1].y, c[i].y, (rpm - c[i - 1].x) / (c[i].x - c[i - 1].x))
	return c[c.size() - 1].y

static func make(car_id: StringName) -> CarSpec:
	var s := CarSpec.new()
	s.id = car_id
	match car_id:
		&"gt":
			# figures: Nissan R35 of 2017 (Nissan's press kit; gears for our slightly larger wheel; grip and start from road tests)
			s.title = "GT Twin Turbo"
			s.engine_name = "Twin-turbo V6, all-wheel drive"
			s.power_hp = 565; s.zero_to_100 = 3.0; s.top_speed_kmh = 315
			s.mass = 1782; s.wheelbase = 2.76; s.track = 1.79; s.cg_height = 0.49; s.front_weight = 0.54
			s.size = Vector3(2.16, 1.38, 4.78); s.ground_clearance = 0.14
			s.body_ahead = -0.073; s.eye = Vector3(-0.355, 0.62, 0.16); s.bonnet = Vector3(0, 0.56, -1.05); s.exhaust = Vector3(0.66, -0.15, 2.30)
			s.drag_area = 0.80; s.lift_area = 0.20
			s.wheel_radius = 0.36; s.wheel_width = 0.27; s.wheel_inertia = 1.5; s.tire_mu = 1.17; s.loose_grip = 0.82; s.rear_grip = 1.10
			s.ride_hz = Vector2(1.9, 2.0); s.bump_travel = 0.10; s.arb = Vector2(26000, 20000)
			s.brake_torque = 7000; s.brake_front = 0.64
			s.idle_rpm = 750; s.limiter_rpm = 7100; s.launch_rpm = 4500
			s.torque_curve = PackedVector2Array([Vector2(600, 330), Vector2(1500, 440), Vector2(2500, 560), Vector2(3300, 633), Vector2(5800, 633), Vector2(6400, 613), Vector2(6800, 592), Vector2(7100, 545)])
			s.engine_inertia = 0.14; s.turbo_share = 0.30; s.turbo_lag = 0.22; s.clutch_capacity = 1150
			s.gears = PackedFloat32Array([4.056, 2.301, 1.595, 1.248, 1.001, 0.796]); s.final_drive = 3.76; s.shift_time = 0.03; s.efficiency = 0.94
			s.front_drive = 0.02; s.front_on_demand = 4300; s.diff_lock = Vector3(0, 900, 0)
		&"rally":
			# figures: Aston Martin Vantage of 2018 (engine, weight, wheelbase), prepared for gravel: raised, all-wheel drive, close six-speed sequential gearbox
			s.title = "Rally V8 Turbo"
			s.engine_name = "Twin-turbo V8, all-wheel drive"
			s.power_hp = 503; s.zero_to_100 = 3.7; s.top_speed_kmh = 240
			s.mass = 1530; s.wheelbase = 2.70; s.track = 1.66; s.cg_height = 0.53; s.front_weight = 0.50
			s.size = Vector3(1.95, 1.36, 4.45); s.ground_clearance = 0.19
			s.body_ahead = 0.03; s.eye = Vector3(-0.355, 0.612, 0.28); s.bonnet = Vector3(0, 0.66, -0.80); s.exhaust = Vector3(0.68, -0.04, 2.12)
			s.drag_area = 0.92; s.lift_area = 0.55
			s.wheel_radius = 0.345; s.wheel_width = 0.235; s.wheel_inertia = 1.3; s.tire_mu = 1.10; s.loose_grip = 1.25
			s.ride_hz = Vector2(1.6, 1.7); s.damping = Vector2(0.5, 0.75); s.bump_travel = 0.17; s.arb = Vector2(15000, 17000)
			s.steer_lock = 0.70; s.brake_torque = 5800; s.brake_front = 0.58; s.handbrake_torque = 4800
			s.idle_rpm = 900; s.limiter_rpm = 7000; s.launch_rpm = 4200
			s.torque_curve = PackedVector2Array([Vector2(700, 300), Vector2(1400, 520), Vector2(2000, 685), Vector2(5000, 685), Vector2(6000, 597), Vector2(6600, 530), Vector2(7000, 455)])
			s.engine_inertia = 0.16; s.turbo_share = 0.4; s.turbo_lag = 0.30; s.clutch_capacity = 1200
			s.gears = PackedFloat32Array([2.90, 2.05, 1.60, 1.30, 1.09, 0.93]); s.final_drive = 4.08; s.shift_time = 0.08
			s.front_drive = 0.5; s.diff_lock = Vector3(300, 600, 500)
		&"offroad":
			# figures: Mercedes G63 AMG 6x6 with the engine of the Brabus 700 (700 PS, 960 Nm, 3,775 kg, limited to 160 km/h, five locks, low range 2.16 : 0.87)
			s.title = "6x6 V8 Biturbo"
			s.engine_name = "Twin-turbo V8, six-wheel drive"
			s.power_hp = 690; s.zero_to_100 = 7.4; s.top_speed_kmh = 160
			s.mass = 3775; s.wheelbase = 3.665; s.rear_axles = 2; s.axle_gap = 1.04; s.track = 1.90; s.cg_height = 0.95; s.front_weight = 0.42
			s.size = Vector3(2.17, 2.30, 5.87); s.ground_clearance = 0.46
			s.body_ahead = 0.044; s.eye = Vector3(-0.37, 0.85, -0.48); s.bonnet = Vector3(0, 0.90, -1.60); s.exhaust = Vector3(0.88, -0.39, 0.17)
			s.drag_area = 2.4
			s.wheel_radius = 0.472; s.wheel_width = 0.32; s.wheel_inertia = 8.0; s.tire_mu = 0.915; s.loose_grip = 1.32; s.nominal_load = 6170
			s.ride_hz = Vector2(1.25, 1.35); s.damping = Vector2(0.45, 0.7); s.bump_travel = 0.24; s.arb = Vector2(60000, 25000)
			s.steer_lock = 0.62; s.brake_torque = 17500; s.brake_front = 0.46; s.handbrake_torque = 13000
			s.idle_rpm = 650; s.limiter_rpm = 6300; s.launch_rpm = 2200
			s.torque_curve = PackedVector2Array([Vector2(500, 420), Vector2(1200, 700), Vector2(2000, 960), Vector2(4500, 960), Vector2(5300, 927), Vector2(5800, 820), Vector2(6300, 690)])
			s.friction_torque = Vector2(45, 0.10); s.engine_inertia = 0.35; s.turbo_share = 0.45; s.turbo_lag = 0.5; s.clutch_capacity = 1700; s.efficiency = 0.76
			s.gears = PackedFloat32Array([4.38, 2.86, 1.92, 1.37, 1.00, 0.82, 0.73]); s.final_drive = 4.9; s.low_range = 2.48; s.shift_time = 0.30
			s.front_drive = 0.30; s.diff_lock = Vector3(400, 1500, 3000); s.limited_kmh = 160
		_:
			s.id = &"supercar"
			# figures: Lamborghini Murcielago LP640, the car its engine was recorded from (gears for our slightly larger wheel; grip from road tests)
			s.title = "V12 Supercar"
			s.engine_name = "Mid V12, all-wheel drive"
			s.power_hp = 631; s.zero_to_100 = 3.4; s.top_speed_kmh = 340
			s.mass = 1665; s.wheelbase = 2.65; s.track = 1.66; s.cg_height = 0.46; s.front_weight = 0.43
			s.size = Vector3(2.17, 1.17, 4.60); s.ground_clearance = 0.11; s.body_ahead = 0.285
			s.eye = Vector3(-0.36, 0.48, -0.27); s.exhaust = Vector3(0.25, 0.19, 1.96)
			s.drag_area = 0.77; s.lift_area = 0.25; s.aero_front = 0.42
			s.wheel_radius = 0.345; s.wheel_width = 0.30; s.wheel_inertia = 1.4; s.tire_mu = 1.15; s.loose_grip = 0.80; s.rear_grip = 1.10
			s.ride_hz = Vector2(2.1, 2.25); s.bump_travel = 0.075; s.arb = Vector2(20000, 40000)
			s.brake_torque = 6800; s.brake_front = 0.58
			s.idle_rpm = 950; s.limiter_rpm = 8200; s.launch_rpm = 6500
			s.torque_curve = PackedVector2Array([Vector2(800, 330), Vector2(2000, 440), Vector2(3000, 525), Vector2(4000, 580), Vector2(5000, 630), Vector2(6000, 660), Vector2(7000, 620), Vector2(8000, 562), Vector2(8200, 535)])
			s.engine_inertia = 0.18; s.clutch_capacity = 1100
			s.gears = PackedFloat32Array([3.091, 2.105, 1.565, 1.241, 1.065, 0.939]); s.final_drive = 3.09; s.shift_time = 0.15
			s.front_drive = 0.30; s.diff_lock = Vector3(200, 700, 500)
	return s
