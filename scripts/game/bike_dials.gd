class_name BikeDials
extends CarDials
## The colour screen of a motorbike: revs along the top, a large gear, speed, and how far it leans.

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.006, 0.008, 0.011))
	var pt := car.powertrain
	var bike := car as Bike
	var limit := car.spec.limiter_rpm
	var full := ceilf(limit / 1000.0)
	var hot := pt.rpm > limit * 0.94
	var wide := size.x - 48.0
	for i in 64:       # the bar grows taller towards the red
		var t := i / 64.0
		var on := t * full * 1000.0 < pt.rpm
		var red := t * full * 1000.0 > limit * 0.94
		var c := (RED if red or hot else Color(0.35, 0.80, 1.0).lerp(WHITE, t)) if on else (Color(0.25, 0.04, 0.03) if red else Color(0.10, 0.12, 0.15))
		var tall := 34.0 + 40.0 * t
		draw_rect(Rect2(24 + t * wide, 100 - tall, wide / 64.0 - 2.0, tall), c)
	for i in range(0, int(full) + 1, 2): _write(str(i), Vector2(24 + wide * i / full, 124), 20, DIM, 40)
	_write("1" if pt.gear < 0 else ("N" if pt.gear == 0 or (absf(car.speed_mps) < 0.3 and car.throttle < 0.05) else str(pt.gear)), Vector2(size.x * 0.5, 292), 190, RED if hot else WHITE, 200)
	_write(str(absi(roundi(car.speed_mps * 3.6))), Vector2(size.x * 0.20, 240), 104, WHITE, 260)
	_write("km/h", Vector2(size.x * 0.20, 276), 26, DIM)
	# lean angle
	var mid := Vector2(size.x * 0.81, 262)
	draw_arc(mid, 84, PI * 1.17, PI * 1.83, 32, Color(0.16, 0.19, 0.23), 7.0, true)
	var way := Vector2.from_angle(-PI / 2 + bike.lean)
	draw_line(mid, mid + way * 84, RED if absf(bike.lean) > 0.85 else WHITE, 6.0, true)
	_write("%d°" % absi(roundi(rad_to_deg(bike.lean))), mid + Vector2(0, 38), 34, WHITE, 120)
	for row in [["GAS", car.throttle, WHITE, 24.0], ["BRAKE", car.brake, RED, size.x * 0.52]]:
		draw_string(get_theme_default_font(), Vector2(row[3], 356), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, DIM)
		draw_rect(Rect2(row[3] + 84, 340, 180, 14), Color(0.12, 0.14, 0.17))
		draw_rect(Rect2(row[3] + 84, 340, 180 * float(row[1]), 14), row[2])
