class_name CarDials
extends Control
## The live instrument screen behind the steering wheel.
const WHITE := Color(0.93, 0.96, 1.0)
const RED := Color(1.0, 0.13, 0.06)
const DIM := Color(0.45, 0.52, 0.6)
var car: Car
var heat := 20.0

func _process(_dt: float) -> void:
	queue_redraw()

func _write(text: String, at: Vector2, px: int, color: Color, width := 300.0) -> void:
	draw_string(get_theme_default_font(), at - Vector2(width / 2, 0), text, HORIZONTAL_ALIGNMENT_CENTER, width, px, color)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.008, 0.010, 0.014))
	var pt := car.powertrain
	var limit := car.spec.limiter_rpm
	var mid := Vector2(size.x * 0.5, size.y * 0.69)   # the hood hides the top sixth from the driver
	# rev counter: an arc from lower left to lower right
	var from := deg_to_rad(158.0)
	var sweep := deg_to_rad(224.0)
	var r := size.y * 0.47
	var full := ceilf(limit / 1000.0)
	draw_arc(mid, r, from, from + sweep, 64, Color(0.12, 0.14, 0.17), 12.0, true)
	draw_arc(mid, r, from + sweep * (limit - 700.0) / (full * 1000.0), from + sweep, 16, Color(0.5, 0.05, 0.03), 12.0, true)
	var part := clampf(pt.rpm / (full * 1000.0), 0.0, 1.0)
	draw_arc(mid, r, from, from + sweep * maxf(part, 0.004), 64, RED if pt.rpm > limit - 700.0 else WHITE, 12.0, true)
	for i in int(full) + 1:
		var way := Vector2.from_angle(from + sweep * i / full)
		draw_line(mid + way * (r - 14), mid + way * (r - 7), DIM, 2.0, true)
		_write(str(i), mid + way * (r - 26) + Vector2(0, 6), 17, DIM, 40)
	_write("R" if pt.gear < 0 else ("N" if pt.gear == 0 else str(pt.gear)), mid + Vector2(0, 22), 78, RED if pt.rpm > limit - 700.0 else WHITE, 90)
	_write(str(absi(roundi(car.speed_mps * 3.6))), Vector2(size.x * 0.165, size.y * 0.64), 78, WHITE, 220)
	_write("km/h", Vector2(size.x * 0.165, size.y * 0.83), 22, DIM)
	# right: pedals and brake temperature
	var x := size.x * 0.73
	for row in [["GAS", car.throttle, WHITE], ["BRAKE", car.brake, RED]]:
		var y := size.y * (0.42 if row[0] == "GAS" else 0.60)
		draw_string(get_theme_default_font(), Vector2(x, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, DIM)
		draw_rect(Rect2(x + 70, y - 13, 96, 12), Color(0.12, 0.14, 0.17))
		draw_rect(Rect2(x + 70, y - 13, 96 * float(row[1]), 12), row[2])
	draw_string(get_theme_default_font(), Vector2(x, size.y * 0.80), "DISCS  %d °C" % heat, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.45, 0.1) if heat > 480.0 else DIM)
