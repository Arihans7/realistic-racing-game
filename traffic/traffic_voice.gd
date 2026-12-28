class_name TrafficVoice
extends Node3D
## The sound of one car nearby: engine, tyres, horn. There are only five; they move on to whoever is nearest.

## Two engine recordings of the player's cars each, the slower ones played lower. rpm: idle and what a gear adds.
const ENGINES := {
	&"civic": ["rally", 2, 5, 1.10, Vector2(900, 2300)], &"crown": ["gt", 1, 4, 0.92, Vector2(700, 1500)], &"victoria": ["offroad", 1, 4, 0.95, Vector2(650, 1400)],
	&"prado": ["offroad", 1, 4, 0.85, Vector2(750, 1500)], &"van": ["rally", 1, 4, 0.80, Vector2(850, 2100)], &"fuso": ["offroad", 0, 2, 0.62, Vector2(650, 1300)], &"bus": ["offroad", 0, 2, 0.50, Vector2(560, 1100)]}
const GEARS := [3.5, 7.0, 11.5, 17.0, 24.0, 34.0]      # m/s at which the next one is taken
static var _rpms := {}

var car: TrafficCar
var _low := _player()
var _high := _player()
var _roll := _player()
var _wet := _player()
var _horn := _player()
var _speeds := Vector2(1000, 2000)
var _rpm := 900.0
var _loud := 0.0      # fades in on a new car

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for pair in [[_roll, "roll_tarmac"], [_wet, "roll_wet"], [_horn, "horn"]]: pair[0].stream = _loop("res://assets/audio/sfx/%s.wav" % pair[1])
	for p in [_low, _high, _roll, _wet, _horn]: add_child(p)

func _player() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.unit_size = 7.0
	p.max_distance = 260.0
	p.volume_db = -80.0
	p.bus = Ambience.bus()
	return p

static func _loop(path: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = load(path)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)
	return s

func follow(c: TrafficCar) -> void:
	if c == car: return
	car = c
	_loud = 0.0
	_horn.stop()
	if c == null:
		for p in [_low, _high, _roll, _wet]: p.stop()
		return
	var e: Array = ENGINES[c.type]
	var dir := "res://assets/audio/engines/%s/" % e[0]
	if not _rpms.has(e[0]): _rpms[e[0]] = JSON.parse_string(FileAccess.get_file_as_string(dir + "loops.json")).on
	_speeds = Vector2(_rpms[e[0]][e[1]], _rpms[e[0]][e[2]])
	_low.stream = _loop(dir + "on_%d.wav" % e[1])
	_high.stream = _loop(dir + "on_%d.wav" % e[2])
	_rpm = e[4].x
	global_position = c.global_position + Vector3.UP * 0.6
	for p in [_low, _high, _roll, _wet]: p.play(randf() * 0.5)

func honking() -> bool:
	return _horn.playing

## ear: where the camera is, ear_v: how fast it moves; passing cars change their note.
func update(dt: float, ear: Vector3, ear_v: Vector3) -> void:
	if car == null: return
	global_position = car.global_position + Vector3.UP * 0.6
	_loud = minf(_loud + dt * 3.0, 1.0)
	var e: Array = ENGINES[car.type]
	var v := absf(car.linear_velocity.dot(car.global_basis.z)) if car.loose else car.driver.v
	var gear := 0
	while gear < GEARS.size() - 1 and v > GEARS[gear]: gear += 1
	var want: float = e[4].x + e[4].y * clampf(v / GEARS[gear], 0.0, 1.2) * smoothstep(0.0, 2.0, v)
	_rpm = lerpf(_rpm, want, 1.0 - exp(-6.0 * dt))
	var pull := clampf(0.45 + car.driver.accel * 0.35, 0.2, 1.0) if not car.loose else 0.2
	var here := (ear - global_position)
	var speed := car.linear_velocity if car.loose else -car.global_basis.z * car.driver.v
	var nearer := (speed - ear_v).dot(here.normalized()) if here.length() > 0.5 else 0.0
	var bend := 343.0 / (343.0 - clampf(nearer, -130.0, 130.0))
	var k := clampf(inverse_lerp(_speeds.x, _speeds.y, _rpm), 0.0, 1.0)
	_low.pitch_scale = clampf(_rpm / _speeds.x * e[3] * bend, 0.2, 4.0)
	_high.pitch_scale = clampf(_rpm / _speeds.y * e[3] * bend, 0.2, 4.0)
	_level(_low, sqrt(1.0 - k) * pull, -7.0)
	_level(_high, sqrt(k) * pull, -7.0)
	var wet := Surfaces.under(&"tarmac", global_position) == &"wet"
	var fast := pow(clampf(v / 30.0, 0.0, 1.0), 1.1)
	_level(_roll, fast, -5.0 if not wet else -14.0)
	_level(_wet, fast if wet else 0.0, -4.0)
	_roll.pitch_scale = clampf((0.75 + v / 90.0) * bend, 0.2, 3.0)
	_wet.pitch_scale = clampf((0.8 + v / 160.0) * bend, 0.2, 3.0)
	if car.horn > 0.0 and not _horn.playing:
		_horn.volume_db = 0.0
		_horn.pitch_scale = {&"bus": 0.72, &"fuso": 0.80, &"civic": 1.08}.get(car.type, 1.0)
		_horn.play()
	elif car.horn <= 0.0 and _horn.playing: _horn.stop()

func _level(p: AudioStreamPlayer3D, amount: float, db: float) -> void:
	p.volume_db = linear_to_db(maxf(amount * _loud, 0.0001)) + db
