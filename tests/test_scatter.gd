extends RefCounted
## Where rocks and plants are put on the Coast.
func run(t, _args) -> void:
	var layout := CoastLayout.new()
	var land := TerrainBuilder.new()
	land.load_maps(CoastMap.DIR)
	var a := Scatter.new()
	a.plan(layout, land)
	var b := Scatter.new()
	b.plan(layout, land)
	var total := 0
	for kind in a.spots: total += a.spots[kind].size()
	t.check(total > 20000, "a full landscape (%d things)" % total)
	t.check(a.spots == b.spots, "the same places every time")
	var road := 0
	var sea := 0
	var cliff := 0
	var nearest := 1e9
	var line := {}      # the road's middle every metre, sorted into 20 m squares
	for i in int(layout.length()):
		var q := layout.curve.sample_baked(i)
		var c := Vector2i(floori(q.x / 20.0), floori(q.z / 20.0))
		if not line.has(c): line[c] = PackedVector2Array()
		line[c].append(Vector2(q.x, q.z))
	var looked := 0
	for kind in a.spots:
		for x: Transform3D in a.spots[kind]:
			var p := x.origin
			var c := Vector2i(floori(p.x / 20.0), floori(p.z / 20.0))
			var d := 1e6
			for k in 9:
				for q: Vector2 in line.get(c + Vector2i(k % 3 - 1, k / 3 - 1), PackedVector2Array()): d = minf(d, q.distance_to(Vector2(p.x, p.z)))
			looked += 1
			d -= Scatter.KINDS[kind].wide * x.basis.get_scale().x
			nearest = minf(nearest, d)
			if d < CoastLayout.HALF_WIDTH + 1.5: road += 1
			if Scatter.KINDS[kind].plant and p.y < 1.0: sea += 1
			if Scatter.KINDS[kind].tree and land.steepness(p.x, p.z) > tan(deg_to_rad(40.0)): cliff += 1
	t.check(looked == total, "every one of them was measured")
	t.check(road == 0, "nothing within 1.5 m of the road edge (nearest %.1f m from the middle)" % nearest)
	t.check(sea == 0, "no plants in the sea (%d)" % sea)
	t.check(cliff == 0, "no trees on cliffs (%d)" % cliff)
	land.free()
