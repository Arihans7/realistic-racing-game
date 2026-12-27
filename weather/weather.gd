class_name Weather
extends Node
## Sunset, sunny, rain and dust. Each is a set of numbers for the parts the game already has; a change blends from what is
## on the screen now to the new numbers. The node belongs to the game, so the weather outlives the map.

signal changed(id: StringName)
const IDS: Array[StringName] = [&"sunset", &"sunny", &"rain", &"dust"]
const NAMES := {&"sunset": "Sunset", &"sunny": "Sunny", &"rain": "Rain", &"dust": "Dust storm"}
const OVER_SEA := Vector2(-0.93, -0.37)      # x, z: where the sun stands on every map
## sun_at: the sun in the photo. haze: per metre, contrast is gone after 3.9 / haze. wet, rain, dust: 0 to 1.
## wind, swell: 1 is the light breeze of the sunset. beams: how far lamps light up the air.
const TABLE := {
	&"sunset": {"sky": "res://hdri_sky/coast.hdr", "sun_at": Vector3(-0.5875, 0.1041, 0.8025), "sky_energy": 0.62, "sky_cool": Color(0.62, 0.80, 1.05), "sky_warm": Color(1.12, 0.806, 0.504),
		"sun_energy": 3.4, "sun_color": Color(1.0, 0.66, 0.38), "sun_spread": 0.5, "exposure": 0.95, "cloud_cover": 0.47, "cloud_light": Color(1.0, 0.62, 0.36),
		"air": 1.0, "air_brightness": 0.62, "air_warm": Color(1.0, 0.62, 0.34), "air_cool": Color(0.40, 0.55, 0.78), "haze": 0.0, "haze_color": Color(0.7, 0.7, 0.7), "haze_glow": 0.0,
		"fog": 0.0022, "fog_color": Color(1.0, 0.95, 0.9), "grade": ColorGrade.COAST, "wet": 0.0, "rain": 0.0, "dust": 0.0, "wind": 1.0, "swell": 1.0, "beams": 0.0},
	&"sunny": {"sky": "res://hdri_sky/day.hdr", "sun_at": Vector3(-0.3740, 0.7451, 0.5523), "sky_energy": 0.95, "sky_cool": Color(0.86, 0.96, 1.08), "sky_warm": Color(1.0, 0.98, 0.95),
		"sun_energy": 3.6, "sun_color": Color(1.0, 0.95, 0.87), "sun_spread": 0.5, "exposure": 0.86, "cloud_cover": 0.18, "cloud_light": Color(0.62, 0.60, 0.57),
		"air": 0.9, "air_brightness": 0.75, "air_warm": Color(0.75, 0.78, 0.80), "air_cool": Color(0.42, 0.58, 0.85), "haze": 0.0, "haze_color": Color(0.7, 0.75, 0.8), "haze_glow": 0.0,
		"fog": 0.0008, "fog_color": Color(1.0, 0.98, 0.95), "grade": ColorGrade.SUNNY, "wet": 0.0, "rain": 0.0, "dust": 0.0, "wind": 0.8, "swell": 0.8, "beams": 0.0},
	&"rain": {"sky": "res://hdri_sky/rain.hdr", "sun_at": Vector3(0.1646, 0.5716, 0.8039), "sky_energy": 0.50, "sky_cool": Color(0.88, 0.96, 1.06), "sky_warm": Color(0.92, 0.98, 1.04),
		"sun_energy": 0.0, "sun_color": Color(0.8, 0.88, 1.0), "sun_spread": 4.0, "exposure": 1.0, "cloud_cover": 0.62, "cloud_light": Color(0.02, 0.022, 0.025),
		"air": 1.0, "air_brightness": 0.40, "air_warm": Color(0.70, 0.76, 0.82), "air_cool": Color(0.62, 0.72, 0.82), "haze": 0.0019, "haze_color": Color(0.33, 0.36, 0.39), "haze_glow": 0.0,
		"fog": 0.0045, "fog_color": Color(0.85, 0.92, 1.0), "grade": ColorGrade.RAIN, "wet": 1.0, "rain": 1.0, "dust": 0.0, "wind": 2.2, "swell": 1.35, "beams": 0.5},
	&"dust": {"sky": "res://hdri_sky/dust.hdr", "sun_at": Vector3(0.1662, 0.4768, 0.8632), "sky_energy": 0.60, "sky_cool": Color(1.02, 0.82, 0.60), "sky_warm": Color(1.06, 0.82, 0.56),
		"sun_energy": 2.0, "sun_color": Color(1.0, 0.76, 0.50), "sun_spread": 2.5, "exposure": 0.95, "cloud_cover": 0.15, "cloud_light": Color(0.5, 0.32, 0.18),
		"air": 1.0, "air_brightness": 0.6, "air_warm": Color(1.0, 0.68, 0.40), "air_cool": Color(0.78, 0.60, 0.42), "haze": 0.0070, "haze_color": Color(0.63, 0.455, 0.285), "haze_glow": 0.7,
		"fog": 0.0060, "fog_color": Color(1.0, 0.78, 0.55), "grade": ColorGrade.DUST, "wet": 0.0, "rain": 0.0, "dust": 1.0, "wind": 3.2, "swell": 1.2, "beams": 0.35},
}

const STROKE := 1.15          # seconds the wipers take there and back
static var falling := 0.0      # how hard it rains, for the cars
static var blowing := 0.0      # how much dust is in the air
static var beams := 0.0        # how far lamps light it up
static var clock := 0.0        # the wipers follow it, in picture and sound
var id: StringName = &"sunset"
var now: Dictionary = TABLE[&"sunset"].duplicate(true)      # what is on the screen
var track: Track
var car: Car
var air := WeatherAir.new()
var sound := WeatherSound.new()
var _from: Dictionary = now
var _t := 1.0            # how far the change has come
var _secs := 0.0
var _mirror := true
var _picked := false     # the player has chosen; until then every map wears its own first weather

func _ready() -> void:
	add_child(air)
	add_child(sound)

static func mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	if k >= 1.0: return b.duplicate(true)
	var out := {}
	for key in a:
		if a[key] is Dictionary: out[key] = mix(a[key], b[key], k)
		elif a[key] is String: out[key] = b[key]
		elif a[key] is Vector3: out[key] = (a[key] as Vector3).slerp(b[key], k)
		else: out[key] = lerp(a[key], b[key], k)
	return out

func busy() -> bool:
	return _t < 1.0 or (track != null and track.light.sky_changing())

## Goes over to another weather within so many seconds.
func choose(to: StringName, secs := 6.0) -> void:
	_picked = true
	_go(to, secs)

func next() -> void:
	choose(IDS[(IDS.find(id) + 1) % IDS.size()])

## A new map: it takes on the weather at once.
func attach(to: Track) -> void:
	track = to
	air.track = to
	Components.register(&"weather_effects", air.show_all)
	Components.register(&"wet_reflections", func(on):
		_mirror = on
		Materials.reflect(now.wet > 0.02, _mirror))
	_go(id if _picked else track.first_weather, 0.0)

func _go(to: StringName, secs: float) -> void:
	id = to
	_from = now
	_secs = secs
	_t = 0.0 if secs > 0.0 else 1.0
	if _t >= 1.0: now = TABLE[id].duplicate(true)
	if track:
		track.light.show_sky(id, secs)
		if _t >= 1.0:
			_hand_out()
			track.light.settle()
	changed.emit(id)

func _process(dt: float) -> void:
	_change(dt)
	clock = fmod(clock + dt, STROKE * 1000.0)
	air.follow(dt, now, track.light.shelter, car)
	var cam := get_viewport().get_camera_3d() as ChaseCamera
	sound.follow(dt, now, cam != null and cam.mode == ChaseCamera.Mode.COCKPIT and not cam.look_back, track.light.shelter)

func _change(dt: float) -> void:
	if not busy(): return
	track.light.step_sky(dt)
	if _t >= 1.0: return      # only the sky photo is still behind
	_t = minf(_t + minf(dt, _secs) / _secs, 1.0)
	now = mix(_from, TABLE[id], smoothstep(0.0, 1.0, _t))
	_hand_out()

func _hand_out() -> void:
	track.light.show_weather(now)
	falling = now.rain
	blowing = now.dust
	beams = now.beams
	Materials.weather(now.wet, now.dust)
	Materials.reflect(now.wet > 0.02, _mirror)
	track.take_weather(now)
	Surfaces.set_weather(now.wet, now.dust, track.roof())
	for n in ["wet", "rain", "dust", "wind"]: RenderingServer.global_shader_parameter_set(StringName("weather_" + n), now[n])
