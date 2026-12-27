extends RefCounted
## Boulders in the surf, and the solid that hides what lies behind the hills.
func run(t, _args) -> void:
	var layout := CoastLayout.new()
	var land := TerrainBuilder.new()
	land.load_maps(CoastMap.DIR)
	var s := ShoreRocks.new()
	s.plan(layout, land)
	t.check(s.rocks.size() > 60, "rocks in the surf (%d)" % s.rocks.size())
	var close := 0
	var dry := 0
	for x: Transform3D in s.rocks:
		var near := layout.curve.get_closest_point(x.origin)
		if Vector2(near.x - x.origin.x, near.z - x.origin.z).length() < 25.0: close += 1
	for x: Transform3D in s.rocks:
		if land.height(x.origin.x, x.origin.z) > 3.0: dry += 1
	t.check(close == 0, "none near the road (%d)" % close)
	t.check(dry == 0, "surf rocks stand at the waterline (%d do not)" % dry)
	# what hides things must never stick out of the real ground, or visible things vanish
	var o := OcclusionCulling.hills(land)
	var v: PackedVector3Array = o.occluder.get_vertices()
	var idx: PackedInt32Array = o.occluder.get_indices()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var out := 0
	for i in 30000:
		var k := rng.randi_range(0, idx.size() / 3 - 1) * 3
		var a := rng.randf()
		var b := rng.randf() * (1.0 - a)
		var p := v[idx[k]] * a + v[idx[k + 1]] * b + v[idx[k + 2]] * (1.0 - a - b)
		if p.y > land.height(p.x, p.z) + 0.1: out += 1
	t.check(idx.size() > 3000 and out == 0, "the hill occluder stays under the ground (%d of 30000 points do not)" % out)
	o.free()
	s.free()
	land.free()
