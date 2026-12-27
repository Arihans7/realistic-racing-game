class_name Ambience
extends Node3D
## Surf from the nearest bit of shore, a light sea wind, and echo inside the tunnel.

const BUS := &"World"
var _shore := PackedVector3Array()
var _surf: Array[AudioStreamPlayer3D] = []
var _wind := AudioStreamPlayer.new()
var _tick := 0

## The bus every sound outside the menus plays on. Its echo is off unless a map asks for it.
static func bus() -> StringName:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		var r := AudioEffectReverb.new()
		r.room_size = 0.82
		r.damping = 0.35
		r.spread = 1.0
		r.hipass = 0.12
		r.predelay_msec = 28.0
		r.dry = 1.0
		r.wet = 0.0
		AudioServer.add_bus_effect(i, r)
		AudioServer.set_bus_effect_enabled(i, 0, false)
	return BUS

## 0 outside the tunnel, rising to 1 within its first 25 m. depth: metres inside.
static func echo(depth: float) -> float:
	return clampf(depth / 25.0, 0.0, 1.0)

static func set_echo(amount: float) -> void:
	var i := AudioServer.get_bus_index(bus())
	AudioServer.set_bus_effect_enabled(i, 0, amount > 0.0)
	(AudioServer.get_bus_effect(i, 0) as AudioEffectReverb).wet = 0.42 * amount

func _init() -> void:
	var n := CoastLayout.SHORE.size()
	for i in n:
		var a := CoastLayout.SHORE[i]
		var b := CoastLayout.SHORE[(i + 1) % n]
		for k in int(a.distance_to(b) / 20.0) + 1:
			var p := a.lerp(b, k * 20.0 / a.distance_to(b))
			_shore.append(Vector3(p.x, 0, p.y))

func _ready() -> void:
	for i in 2:
		var p := AudioStreamPlayer3D.new()
		p.stream = _loop("surf")
		p.unit_size = 38.0
		p.max_distance = 900.0
		p.volume_db = -2.0
		p.pitch_scale = [1.0, 0.87][i]
		p.bus = bus()
		add_child(p)
		p.play(i * 5.0)
		_surf.append(p)
	_wind.stream = _loop("wind")
	_wind.volume_db = -27.0
	_wind.pitch_scale = 0.55
	_wind.bus = bus()
	add_child(_wind)
	_wind.play()

static func _loop(id: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = load("res://assets/audio/sfx/%s.wav" % id)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(s.get_length() * s.mix_rate)
	return s

func nearest(at: Vector3) -> int:
	var best := 0
	for i in _shore.size():
		if _shore[i].distance_squared_to(at) < _shore[best].distance_squared_to(at): best = i
	return best

## at: the listener; e: how much echo, 0 to 1.
func follow(at: Vector3, e: float) -> void:
	set_echo(e)
	_wind.volume_db = lerpf(-27.0, -60.0, e)
	var i := nearest(at)
	for k in 2: _surf[k].global_position = _surf[k].global_position.lerp(_shore[posmod(i + (k * 4 - 2), _shore.size())], 0.25)
	for s in _surf: s.volume_db = lerpf(-2.0, -34.0, e)      # rock keeps the sea out
