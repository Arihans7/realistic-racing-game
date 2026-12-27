extends RefCounted
## Tyre marks, posts, signs and solid rocks along the Coast road.
func run(t, _args) -> void:
	var layout := CoastLayout.new()
	var full := layout.length()
	var zones := 0
	var before := 0.0
	var aimless := 0
	for i in int(full / 5.0):
		var b: float = layout.braking(i * 5.0)
		if b > 0.3 and before <= 0.3:
			zones += 1
			var sharpest := 0.0
			for k in 40: sharpest = maxf(sharpest, absf(layout.bend(i * 5.0 + k * 5.0, 12.0)))
			if sharpest < 1.0 / 260.0: aimless += 1
		before = b
	t.check(zones >= 4 and zones <= 25, "braking zones on the lap (%d)" % zones)
	t.check(aimless == 0, "every braking zone leads into a bend (%d do not)" % aimless)
	t.check(layout.braking(250.0) < 0.05, "no braking marks half way down the beach straight")
	var side := Roadside.new()
	side.plan(layout)
	var bad := 0
	for x: Transform3D in (side.posts + side.signs):
		var d := layout.curve.get_closest_offset(x.origin)
		var near := layout.curve.sample_baked(d)
		if Vector2(near.x - x.origin.x, near.z - x.origin.z).length() < CoastLayout.HALF_WIDTH + 0.5: bad += 1
		if CoastLayout.within(d, CoastLayout.TUNNEL): bad += 1
	t.check(side.posts.size() > 100, "posts along the lap (%d)" % side.posts.size())
	t.check(side.signs.size() > 15, "arrow signs in the bends (%d)" % side.signs.size())
	t.check(bad == 0, "no post or sign on the road or in the tunnel (%d)" % bad)
	var wrong := 0
	for x: Transform3D in side.signs:   # the board's front (+Z) must look back at the driver
		var d := layout.curve.get_closest_offset(x.origin)
		var ahead := (layout.curve.sample_baked(fposmod(d + 2.0, full)) - layout.curve.sample_baked(d)).normalized()
		if x.basis.z.normalized().dot(ahead) > -0.5: wrong += 1
	t.check(wrong == 0, "signs face the driver (%d do not)" % wrong)
	t.root.add_child(side)
	side.build()
	for what in ["posts", "signs"]:
		var spot: Transform3D = side.get(what)[10]
		var size := Vector3(2.0, 1.2, 4.6)
		t.check(side.knock(spot.translated_local(Vector3(1.4, 0.5, 0)), size) == 0, "a car passing beside %s leaves them standing" % what)
		t.check(side.knock(spot.translated_local(Vector3(0.8, 0.5, 2.2)), size) == 1 and side.knock(spot, size) == 0, "one of the %s that a car's nose hits falls once" % what)
	t.check(side.find_children("*", "CollisionShape3D", true, false).is_empty(), "nothing at the roadside stops a car dead")
	side.free()
	var land := TerrainBuilder.new()
	land.load_maps(CoastMap.DIR)
	var s := Scatter.new()
	s.plan(layout, land)
	var want := 0
	for id in [&"boulder_a", &"boulder_b", &"boulder_c", &"tree_a", &"tree_b"]:
		for x: Transform3D in s.spots[id]:
			var near := layout.curve.get_closest_point(x.origin)
			if Vector2(near.x - x.origin.x, near.z - x.origin.z).length() < 60.0: want += 1
	var solid := s.solids()
	t.check(want > 50 and solid.size() >= want, "rocks and trees near the road are solid (%d of %d)" % [solid.size(), want])
	s.free()
	land.free()
