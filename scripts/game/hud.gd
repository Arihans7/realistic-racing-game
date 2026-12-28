class_name Hud
extends Control
## Speed, gear and rev bar, plus the garage menu and help line.

signal picked(id: StringName)
signal map_changed(step: int)
signal weather_changed
const MAP_NAMES := {&"coast": "Coast, sunset highway, 6 km", &"test": "Test track"}
var map_id: StringName = &"coast"
var weather_id: StringName = &"sunset":
	set(to):
		if to != weather_id: _weather_shown = 3.5
		weather_id = to
var _weather_shown := 0.0      # seconds its name still stays on the screen
var car: Car
var menu_open := true
var loading := false       # a map is being loaded: say so and take no input
var selected := 0
var fps_on := true
var cinematic := false:       # only the picture, between two black bars
	set(on):
		cinematic = on
		_since = 0.0
var _since := 0.0
const FAINT := Color(1, 1, 1, 0.55)
const RED := Color(0.95, 0.16, 0.10)
const PLATE := Color(0.02, 0.025, 0.03, 0.62)
const PANEL := 486.0         # instruments and tyre display, from the right edge
const NOTE_AT := 0.24        # tyre message, share of the screen height: above the car
const HELP := [
	"WASD or arrows: drive    Space: handbrake    W + S standing still: burnout    R: reset    V: look back    L: low range",
	"C: camera    F: free camera (turn with the mouse, wheel: distance)    K: cinematic camera    P: paint    T: weather",
	"1 2 3: ABS, traction, stability    F1: graphics    Tab: garage    Esc: quit"]

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func _process(dt: float) -> void:
	_since += dt
	_weather_shown = maxf(0.0, _weather_shown - dt)
	queue_redraw()

func _text(at: Vector2, s: String, px: int, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(get_theme_default_font(), at, s, align, width, px, color)

func _draw() -> void:
	if menu_open:
		_menu()
	elif cinematic:
		_film()
		return
	elif car:
		_dash()
	if fps_on:
		_text(Vector2(size.x - 130, 34), "%d fps" % Engine.get_frames_per_second(), 20, FAINT)

func _film() -> void:
	var bar := maxf(0.0, (size.y - size.x / 2.39) * 0.5)
	draw_rect(Rect2(0, 0, size.x, bar), Color.BLACK)
	draw_rect(Rect2(0, size.y - bar, size.x, bar), Color.BLACK)
	_text(Vector2(40, size.y - bar * 0.5 + 7), "K: back to driving", 20, Color(1, 1, 1, 0.6 * clampf(4.0 - _since, 0.0, 1.0)))

func _dash() -> void:
	var pt := car.powertrain
	var spec := car.spec
	var o := Vector2(size.x - 400, size.y - 190)
	draw_rect(Rect2(o, Vector2(360, 150)), PLATE)
	_text(o + Vector2(14, 92), str(absi(roundi(car.speed_mps * 3.6))), 84, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 190)
	_text(o + Vector2(212, 92), "km/h", 22, FAINT)
	_text(o + Vector2(280, 92), "R" if pt.gear < 0 else ("N" if pt.gear == 0 else str(pt.gear)), 84, RED if pt.rpm > spec.limiter_rpm * 0.94 else Color.WHITE)
	var f := clampf(pt.rpm / spec.limiter_rpm, 0.0, 1.0)
	for i in 40:
		var t := i / 40.0
		var c := (RED if t > 0.88 else Color.WHITE) if t < f else Color(1, 1, 1, 0.15)
		draw_rect(Rect2(o + Vector2(14 + i * 8.3, 112), Vector2(6, 20)), c)
	_tyres(o + Vector2(-86, 0))
	var lights := []
	if not car.abs_on: lights.append("ABS off")
	if not car.tc_on: lights.append("Traction control off")
	if not car.esc_on: lights.append("Stability off")
	if pt.use_low_range: lights.append("Low range")
	_text(o + Vector2(0, -14), "   ".join(lights), 20, Color(1.0, 0.75, 0.25))
	if car is Bike and (car as Bike).crashed: _text(Vector2(0, size.y * 0.30), "R: back on the bike", 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if weather_note() != "": _text(Vector2(0, size.y * 0.14), weather_note(), 40, Color(1, 1, 1, minf(_weather_shown, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	for i in HELP.size(): _text(Vector2(40, size.y - 92 + i * 26), HELP[i], 18, FAINT)

func weather_note() -> String:
	return Weather.NAMES[weather_id] if _weather_shown > 0.0 and not menu_open else ""

## The weather in the garage menu, below the map.
func weather_line() -> Rect2:
	return Rect2(size.x * 0.06, size.y * 0.20 + 53, 520, 34)

## The four treads, seen from above: blue cold, green ready, red too hot.
func _tyres(o: Vector2) -> void:
	draw_rect(Rect2(o, Vector2(76, 150)), PLATE)
	for i in car.wheels.size():
		var r := tread(i, car.wheels.size())
		draw_rect(Rect2(o + r.position, r.size), heat_color(car.wheels[i].temp))
	var note := tyre_note(car)
	if note != "": _text(Vector2(0, size.y * NOTE_AT), note, 30, heat_color(car.wheels[-1].temp), HORIZONTAL_ALIGNMENT_CENTER, size.x)

## Where tread number i of so many is drawn on the display.
static func tread(i: int, count: int) -> Rect2:
	if count == 2: return Rect2(29, 18 + i * 64, 18, 50)
	var step := 128.0 / (count / 2)
	return Rect2(14 + (i % 2) * 30, 18 + (i / 2) * step, 18, step - 14.0)

static func heat_color(temp: float) -> Color:
	var cold := Color(0.42, 0.62, 0.95)
	var ready := Color(0.30, 0.90, 0.42)
	return cold.lerp(ready, smoothstep(40.0, 75.0, temp)) if temp < 115.0 else ready.lerp(RED, smoothstep(115.0, 150.0, temp))

static func tyre_note(c: Car) -> String:
	var temp := c.wheels[2].temp * 0.5 + c.wheels[3].temp * 0.5 if c.wheels.size() > 2 else c.wheels[1].temp
	if temp > 135.0: return "Tyres too hot: less grip"
	if not c.burnout: return ""
	return "Warming the tyres" if temp < 75.0 else "Tyres ready: let go of the brake"

func _menu() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.012, 0.016, 0.45))
	var left := size.x * 0.06
	_text(Vector2(left, size.y * 0.20), "Choose a car or a bike", 56)
	_text(Vector2(left, size.y * 0.20 + 38), "Loading the other map..." if loading else "Map:   <   %s   >" % MAP_NAMES[map_id], 26)
	_text(Vector2(left, weather_line().end.y - 8), "Weather:   %s   (T)" % Weather.NAMES[weather_id], 26)
	for i in CarSpec.IDS.size():
		var s := CarSpec.make(CarSpec.IDS[i])
		var box := row(i)
		draw_rect(box, Color(0.85, 0.20, 0.05, 0.9) if i == selected else PLATE)
		_text(box.position + Vector2(22, 40), s.title, 32)
		_text(box.position + Vector2(22, 71), s.engine_name, 19, Color(1, 1, 1, 0.8))
		_text(box.position + Vector2(box.size.x - 330, 40), "%d hp   %d kg" % [s.power_hp, s.mass - s.rider_mass], 22, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 310)
		_text(box.position + Vector2(box.size.x - 330, 71), "0-100 in %.1f s   %d km/h" % [s.zero_to_100, s.top_speed_kmh], 19, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_RIGHT, 310)
	_text(Vector2(left, row(CarSpec.IDS.size()).position.y + 34), "Up and Down: car    Left and Right: map    T: weather    P: paint    Enter: drive    or click    Esc: quit", 20, FAINT)
	var gpu := RenderingServer.get_video_adapter_name()
	if gpu.containsn("Intel") or gpu.containsn("Basic Render"):
		_text(Vector2(left, row(CarSpec.IDS.size()).position.y + 74), "Running on %s, so it will be slow. Restart the PC to bring the main graphics card back." % gpu, 22, Color(1.0, 0.72, 0.2))

func row(i: int) -> Rect2:
	return Rect2(size.x * 0.06, size.y * 0.31 + i * 96, 700, 88)

func _input(e: InputEvent) -> void:
	if not menu_open or loading:
		return
	if e is InputEventKey and e.pressed:
		if e.echo and not e.physical_keycode in [KEY_UP, KEY_W, KEY_DOWN, KEY_S]: return     # a held key steps through cars, never through maps
		match e.physical_keycode:
			KEY_UP, KEY_W: selected = posmod(selected - 1, CarSpec.IDS.size())
			KEY_DOWN, KEY_S: selected = posmod(selected + 1, CarSpec.IDS.size())
			KEY_LEFT, KEY_A: map_changed.emit(-1)
			KEY_RIGHT, KEY_D: map_changed.emit(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: _pick()
	elif e is InputEventJoypadButton and e.pressed:
		match e.button_index:
			JOY_BUTTON_DPAD_UP: selected = posmod(selected - 1, CarSpec.IDS.size())
			JOY_BUTTON_DPAD_DOWN: selected = posmod(selected + 1, CarSpec.IDS.size())
			JOY_BUTTON_DPAD_LEFT: map_changed.emit(-1)
			JOY_BUTTON_DPAD_RIGHT: map_changed.emit(1)
			JOY_BUTTON_Y: weather_changed.emit()
			JOY_BUTTON_A: _pick()
	elif e is InputEventMouse:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and weather_line().has_point(e.position): weather_changed.emit()
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and Rect2(size.x * 0.06, size.y * 0.20 + 8, 520, 44).has_point(e.position): map_changed.emit(1)
		for i in CarSpec.IDS.size():
			if row(i).has_point(e.position):
				selected = i
				if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: _pick()

func _pick() -> void:
	get_viewport().set_input_as_handled()
	picked.emit(CarSpec.IDS[selected])
