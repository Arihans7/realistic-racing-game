class_name WeatherSound
extends Node
## Rain around the car, drops on its roof, wipers and the storm wind.

const LOUD := {"rain": -11.0, "rain_roof": -9.0, "storm": -8.0, "wiper": -19.0}      # dB at full strength
var _players := {}

func _ready() -> void:
	for id in LOUD:
		var p := AudioStreamPlayer.new()
		p.stream = Ambience._loop(id)
		p.volume_db = -80.0
		p.bus = Ambience.bus()
		add_child(p)
		_players[id] = p

## inside: heard from the driver's seat. shelter: 1 deep in the tunnel.
func follow(dt: float, w: Dictionary, inside: bool, shelter: float) -> void:
	var open := 1.0 - shelter
	var want := {"rain": w.rain * open * (0.30 if inside else 1.0), "rain_roof": w.rain * open * float(inside), "storm": w.dust * lerpf(0.12, 1.0, open) * (0.45 if inside else 1.0),
		"wiper": float(inside and w.rain > 0.05)}
	for id in _players:
		var p: AudioStreamPlayer = _players[id]
		var db: float = LOUD[id] + linear_to_db(maxf(want[id], 0.0001))
		p.volume_db = lerpf(p.volume_db, db, 1.0 - exp(-7.0 * dt))
		if p.volume_db > -65.0 and not p.playing: p.play(fmod(Weather.clock, Weather.STROKE) if id == "wiper" else randf() * p.stream.get_length())
		elif p.volume_db < -70.0 and p.playing: p.stop()

func levels() -> Dictionary:
	return {"rain": _players.rain.volume_db, "roof": _players.rain_roof.volume_db, "storm": _players.storm.volume_db, "wiper": _players.wiper.volume_db}
