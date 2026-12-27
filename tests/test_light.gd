extends RefCounted
## Sun direction, exposure and baked tunnel light.
func run(t, _args) -> void:
	# brightness adapts by at most 1.5 stops a second
	var e := 1.0
	for i in 60: e = WorldLight.adapt(e, 8.0, 1.0 / 60.0)
	t.check(e > 1.5 and e <= pow(2.0, 1.5) + 0.01, "exposure rises at most 1.5 stops in a second (x%.2f)" % e)
	for i in 600: e = WorldLight.adapt(e, 0.5, 1.0 / 60.0)
	t.near(e, 0.5, 0.01, "and settles on its target")
	# lamps every 10 m along a straight 100 m tunnel
	var lamps: Array[Vector3] = []
	for i in 10: lamps.append(Vector3(0, 6, -5.0 - i * 10.0))
	var up := Vector3.UP
	var below := TunnelBake.light(Vector3(0, 0, -55), up, lamps, Color(1, 0.8, 0.5), 50.0)
	var between := TunnelBake.light(Vector3(0, 0, -60), up, lamps, Color(1, 0.8, 0.5), 50.0)
	var mouth := TunnelBake.light(Vector3(0, 0, -60), up, lamps, Color(1, 0.8, 0.5), 2.0)
	t.check(below.r > between.r and between.r > 0.0, "brighter under a lamp than between two (%.2f, %.2f)" % [below.r, between.r])
	t.check(below.r > below.b, "lamp light is warm")
	t.check(mouth.b > between.b * 1.5, "daylight comes in at the mouth")
	var back := TunnelBake.light(Vector3(0, 0, -55), Vector3.DOWN, lamps, Color(1, 0.8, 0.5), 50.0)
	t.check(back.r < below.r * 0.4, "a face turned away gets only bounced light")
	# the real map's sun stands where the sky picture shows it, over the sea
	var light := WorldLight.make(Weather.TABLE[&"sunset"])
	var to_sun := light.sun.basis.z
	var up_deg := rad_to_deg(asin(to_sun.y))
	t.check(up_deg > 4.0 and up_deg < 12.0, "sunset: sun %.1f degrees up" % up_deg)
	t.check(to_sun.x < -0.8, "the sun sets over the sea")
	light.free()
	var lut := ColorGrade.make(ColorGrade.COAST)
	t.check(lut.get_width() == 33 and lut.get_depth() == 33, "colour table is 33 steps a side")
	var mid := ColorGrade.map(Color(0.5, 0.5, 0.5), ColorGrade.COAST)
	var dark := ColorGrade.map(Color(0.12, 0.12, 0.12), ColorGrade.COAST)
	t.check(mid.r >= mid.b and dark.b >= dark.r, "warm lights, cool shadows")
	t.check(ColorGrade.map(Color.BLACK, ColorGrade.COAST).get_luminance() < 0.03, "black stays black")
