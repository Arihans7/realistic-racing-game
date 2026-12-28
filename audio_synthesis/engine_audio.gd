class_name EngineAudio
extends Node3D
signal popped(power: float)      # 0.3 a crackle .. 1 a bang
## Live car sound. The on-throttle and the off-throttle engine loops all run in step; every frame the two
## nearest the current rpm are blended and re-pitched, so the note follows the engine exactly.

const ENGINE_DIR := "res://assets/audio/engines/%s/"
const SFX_DIR := "res://assets/audio/sfx/%s.wav"
const VOICES := 6
const BLOWOFF := {&"rally": -11.0, &"gt": -17.0, &"offroad": -19.0}       # how loud the turbo's valve lets go
const BLOWER := 55.0        # whistles of the supercharger per turn of the crank, measured (tools/build_bike_sfx.py)
const GROUND := {&"gravel": "roll_gravel", &"sand": "roll_dirt", &"mud": "roll_dirt", &"grass": "roll_grass"}

var car: Car
var gain_db := 0.0
var _on: Array[AudioStreamPlayer3D] = []
var _off: Array[AudioStreamPlayer3D] = []
var _on_rpm: Array = []
var _off_rpm: Array = []
var _bend := 1.0          # pitch of everything, for a car passing the camera
var _load := 0.0
var _rpm := 0.0
var _layers := {}
var _shots: Array[AudioStreamPlayer3D] = []
var _next := 0
var _was_boost := 0.0
var _was_shifting := false
var _was_throttle := 0.0
var _crackle := 0.0
var _hit_wait := 0.0
var _chirp_wait := 0.0
var _pressed := 0.0       # how far the throttle was open just now

func _ready() -> void:
	car = get_parent()
	var dir := ENGINE_DIR % car.spec.id
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "loops.json"))
	_on_rpm = info.on
	_off_rpm = info.off
	for i in _on_rpm.size(): _on.append(_looping(dir + "on_%d.wav" % i))
	for i in _off_rpm.size(): _off.append(_looping(dir + "off_%d.wav" % i))
	for id in ["squeal", "skid_loose", "roll_gravel", "roll_dirt", "roll_grass", "roll_tarmac", "roll_wet", "wind", "turbo", "gear_whine"]:
		_layers[id] = _looping(SFX_DIR % id)
	if car.spec.blower: _layers["blower"] = _looping(SFX_DIR % "blower")
	for i in VOICES: _shots.append(_player())
	_rpm = car.powertrain.rpm
	for p in _on + _off + _layers.values(): p.play()

func _player() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.unit_size = 9.0
	p.max_distance = 700.0
	p.attenuation_filter_cutoff_hz = 20500.0
	p.max_db = 3.0
	p.bus = Ambience.bus()
	add_child(p)
	return p

func _looping(path: String) -> AudioStreamPlayer3D:
	var p := _player()
	var s: AudioStreamWAV = load(path)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)
	p.stream = s
	p.volume_db = -80.0
	return p

func _shot(id: String, db: float, pitch := 1.0) -> void:
	var p := _shots[_next]
	_next = (_next + 1) % VOICES
	p.stream = load(SFX_DIR % id)
	p.volume_db = db + gain_db
	p.pitch_scale = pitch
	p.play()

func _level(id: String, amount: float, db: float, pitch := 1.0) -> void:
	var p: AudioStreamPlayer3D = _layers[id]
	p.volume_db = linear_to_db(maxf(amount, 0.0001)) + db + gain_db
	p.pitch_scale = clampf(pitch * _bend, 0.05, 8.0)

func _engine(voices: Array[AudioStreamPlayer3D], rpms: Array, amount: float, db: float) -> void:
	var mix := blend(_rpm, rpms)
	for i in voices.size():
		voices[i].pitch_scale = clampf(_rpm / rpms[i] * _bend, 0.05, 8.0)
		voices[i].volume_db = linear_to_db(maxf(mix.get(i, 0.0) * amount, 0.0001)) + gain_db + db

## Weights of the loops around this rpm: {index: weight}. Loops are in step, so weights add to 1.
static func blend(rpm: float, rpms: Array) -> Dictionary:
	if rpm <= rpms[0]: return {0: 1.0}
	for i in range(1, rpms.size()):
		if rpm < rpms[i]:
			var t: float = log(rpm / rpms[i - 1]) / log(rpms[i] / rpms[i - 1])
			return {i - 1: 1.0 - t, i: t}
	return {rpms.size() - 1: 1.0}

func _process(dt: float) -> void:
	var pt := car.powertrain
	var spec := car.spec
	_rpm = lerpf(_rpm, pt.rpm, 1.0 - exp(-45.0 * dt))
	_load = lerpf(_load, clampf(pt.engine_load * 1.2 + 0.1, 0.0, 1.0), 1.0 - exp(-22.0 * dt))
	var high := clampf((_rpm - spec.idle_rpm) / (spec.limiter_rpm - spec.idle_rpm), 0.0, 1.0)
	var loud := lerpf(0.30, 1.0, pow(high, 0.7)) * lerpf(0.55, 1.0, _load)
	var cam := get_viewport().get_camera_3d() as ChaseCamera
	_bend = cam.doppler() if cam and cam.car == car else 1.0
	_engine(_on, _on_rpm, loud * sqrt(_load), 4.0)
	_engine(_off, _off_rpm, loud * sqrt(1.0 - _load), 2.0)

	var speed := absf(car.speed_mps)
	var squeal := 0.0
	var loose := 0.0
	var on_loose := {"roll_gravel": 0.0, "roll_dirt": 0.0, "roll_grass": 0.0}
	var on_hard := 0.0
	var on_wet := 0.0
	var each := 1.0 / car.wheels.size()
	for w in car.wheels:
		if not w.contact: continue
		if w.surf.loose:
			on_loose[GROUND.get(w.surface, "roll_dirt")] += each
			loose += clampf(w.slip_speed / 7.0, 0.0, 1.0) * 1.6 * each
		else:
			on_hard += each
			if w.surface == &"wet": on_wet += each
			var bite: float = {&"tarmac": 1.0, &"dusty": 0.6}.get(w.surface, 0.25)
			squeal += clampf(w.slip - 0.75, 0.0, 1.0) * clampf(w.slip_speed / 3.0, 0.0, 1.0) * clampf(w.load / spec.nominal_load, 0.0, 1.5) * 1.8 * each * bite
	_level("squeal", minf(squeal, 1.0), -3.0, 0.9 + 0.25 * clampf(speed / 40.0, 0.0, 1.0))
	_level("skid_loose", minf(loose, 1.0), -2.0, 0.9 + 0.2 * clampf(speed / 30.0, 0.0, 1.0))
	for id in on_loose: _level(id, on_loose[id] * pow(clampf(speed / 24.0, 0.0, 1.0), 0.8), 1.0, lerpf(0.88, 1.15, clampf(speed / 45.0, 0.0, 1.0)))     # faster is louder, hardly higher
	_level("roll_tarmac", on_hard * pow(clampf(speed / 70.0, 0.0, 1.0), 1.2), -5.0, 0.7 + speed / 90.0)
	_level("roll_wet", on_wet * pow(clampf(speed / 38.0, 0.0, 1.0), 0.9), -4.0, 0.80 + speed / 160.0)      # tyres cutting through water
	_level("wind", pow(clampf(speed / 85.0, 0.0, 1.0), 1.8 if not spec.bike else 1.4), -1.0 if not spec.bike else 2.0, 0.7 + speed / 130.0)
	if spec.turbo_share > 0.0:
		if not spec.blower: _level("turbo", pow(pt.boost, 2.0) * high, -15.0, 0.6 + 1.5 * pt.boost * (0.4 + high))
		if spec.blower:
			_level("blower", pow(high, 1.4) * (0.22 + 0.78 * _load), -15.0, _rpm / 60.0 * BLOWER / 4000.0)
			_pressed = maxf(car.throttle, _pressed - dt * 2.5)      # a finger lets go within some frames
			if _pressed > 0.55 and car.throttle < 0.25 and _chirp_wait <= 0.0 and high > 0.25:
				_shot("chirp_%d" % (randi() % 3), lerpf(-9.0, 1.0, clampf(high * 1.3, 0.0, 1.0)), lerpf(0.85, 1.12, high) * randf_range(0.97, 1.03))
				_chirp_wait = 0.6
				_pressed = 0.0
		elif _was_boost > 0.55 and car.throttle < 0.2 and _was_throttle >= 0.2 and BLOWOFF.has(spec.id):
			_shot("blowoff", BLOWOFF[spec.id], randf_range(0.95, 1.08))
	var whine := clampf(speed / 30.0, 0.0, 1.0) * (0.35 + 0.65 * _load)
	_level("gear_whine", whine, -13.0 if spec.id == &"rally" else (-26.0 if spec.bike else -22.0), maxf(_rpm / 60.0 * 14.0 / 600.0, 0.05))

	var shifting := pt.shifting > 0.0
	if shifting and not _was_shifting and speed > 2.0:
		_shot("shift", -12.0, randf_range(0.9, 1.1))
		if car.throttle > 0.7:
			popped.emit(randf_range(0.7, 1.0))
			_shot("pop_%d" % (randi() % 4), -5.0 if not spec.bike else -8.0, randf_range(0.85, 1.1) if not spec.bike else randf_range(1.15, 1.4))      # quickshifter
			if spec.blower and high > 0.4: _shot("chirp_1", -11.0, randf_range(1.0, 1.1))
	# unburnt fuel pops in a hot exhaust when the throttle shuts at high revs
	if _was_throttle > 0.6 and car.throttle <= 0.6 and high > 0.45:
		_crackle = 0.9
	_crackle = maxf(0.0, _crackle - dt)
	if _crackle > 0.0 and _load < 0.4 and randf() < dt * 14.0:
		var bang := randf()       # a louder pop has a bigger flame
		popped.emit(lerpf(0.3, 0.8, bang))
		_shot("pop_%d" % (randi() % 4), lerpf(-16.0, -7.0, bang), randf_range(0.8, 1.3))
	_hit_wait -= dt
	_chirp_wait -= dt
	if car.impact > 1.5 and _hit_wait <= 0.0:
		_shot("impact_%d" % (randi() % 3), linear_to_db(clampf(car.impact / 10.0, 0.1, 1.0)) + 2.0, randf_range(0.85, 1.15))
		_hit_wait = 0.15
	_was_shifting = shifting
	_was_boost = maxf(pt.boost, _was_boost - dt * 3.0)
	if car.throttle <= 0.6 or _was_throttle < car.throttle: _was_throttle = car.throttle
