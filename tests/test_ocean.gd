extends RefCounted
func run(t, _args) -> void:
	var most := 0.0
	for w in Ocean.WAVES: most += w.z
	var high := -9.0
	var low := 9.0
	var steep := 0.0
	for i in 4000:
		var p := Vector2((i * 37) % 991, (i * 53) % 877) * 1.7
		var h := Ocean.height(p, i * 0.11)
		high = maxf(high, h)
		low = minf(low, h)
		steep = maxf(steep, absf(Ocean.height(p + Vector2(0.5, 0), i * 0.11) - h) / 0.5)
	t.check(high <= most and low >= -most, "waves stay within their size (%.2f to %.2f, limit %.2f)" % [low, high, most])
	t.check(high > most * 0.4 and low < -most * 0.4, "the sea really moves")
	t.check(steep < 0.45, "no wave steeper than water can stand (%.2f)" % steep)
	t.check(Ocean.height(Vector2(12, 34), 5.6) == Ocean.height(Vector2(12, 34), 5.6), "same place and time, same height")
	t.check(Ocean.height(Vector2(12, 34), 5.6) != Ocean.height(Vector2(12, 34), 6.6), "and it changes with time")
