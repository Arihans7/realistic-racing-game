extends RefCounted
## Ground, road and rescue on the real Coast map. `-- coast_drive ground|drive|edges|rescue`, no argument does all.
var t
var map: CoastMap

func ray(from: Vector3, down := 60.0) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * down, 1)
	return map.get_world_3d().direct_space_state.intersect_ray(q)

static func kind(hit: Dictionary) -> StringName:
	return Car.surface_of(hit.collider, hit.position) if not hit.is_empty() else &"nothing"

func run(tree, args) -> void:
	t = tree
	var part: String = args[0] if args.size() > 0 else "all"
	var began := Time.get_ticks_msec()
	map = CoastMap.new()
	t.root.add_child(map)
	var load_s := (Time.get_ticks_msec() - began) / 1000.0
	for i in 3: await t.physics_frame
	if part in ["all", "ground"]:
		t.check(load_s < 8.0, "map loads in %.1f s" % load_s)
		ground()
	if part in ["all", "drive"]: await drive()
	if part in ["all", "edges"]: await edges()
	if part in ["all", "rescue"]: await rescue()
	if is_instance_valid(map): map.queue_free()

func ground() -> void:
	var worst := 0.0
	var wrong := 0
	var poke := 0
	var full := map.length()
	for i in int(full / 5.0):
		var x := map.road_transform(i * 5.0)
		for side in [-4.0, 0.0, 4.0]:
			var p: Vector3 = x * Vector3(side, 0, 0)
			var hit := ray(p + Vector3.UP * 2.0)
			if kind(hit) != &"tarmac": wrong += 1
			else: worst = maxf(worst, absf(hit.position.y - p.y))
		for side in [-6.0, -3.0, 0.0, 3.0, 6.0]:
			var p: Vector3 = x * Vector3(side, 0, 0)
			if map.terrain.height(p.x, p.z) > p.y - 0.1: poke += 1
	t.check(wrong == 0, "tarmac under the whole lap (%d misses)" % wrong)
	t.check(worst < 0.02, "road surface is where the lap says (%.3f m off)" % worst)
	t.check(poke == 0, "land never comes through the road (%d places)" % poke)
	# every joint between road pieces, and everything between them: a wheel must never meet a step
	var step := 0.0
	var where := 0.0
	for side in [-5.0, -0.8, 0.8, 5.0]:
		var last := NAN
		for i in int(full * 2.0) + 1:
			var x := map.road_transform(i * 0.5)
			var hit := ray(x * Vector3(side, 1.0, 0), 3.0)
			var off: float = (x.affine_inverse() * hit.position).y if hit else -1.0
			if absf(off - last) > step:
				step = absf(off - last)
				where = i * 0.5
			last = off
	t.check(step < 0.005, "no step anywhere along the lap (%.1f mm at %.0f m)" % [step * 1000.0, where])
	# beside the tarmac at the tunnel's openings: no hole and no lip
	var worst_hole := 0.0
	var worst_lip := 0.0
	var spot := ""
	for mouth in [CoastLayout.TUNNEL.x, CoastLayout.TUNNEL.y]:
		for side in [-7.0, -6.2, 6.2, 7.0]:
			var last := NAN
			for i in 121:
				var x := map.road_transform(mouth - 15.0 + i * 0.25)
				var hit := ray(x * Vector3(side, 1.0, 0), 3.0)
				var off: float = (x.affine_inverse() * hit.position).y if hit else -2.0
				if off < worst_hole:
					worst_hole = off
					spot = "%.1f m along, %.1f m across" % [mouth - 15.0 + i * 0.25, side]
				if not is_nan(last): worst_lip = maxf(worst_lip, absf(off - last))
				last = off
	t.check(worst_hole > -0.15 and worst_lip < 0.02, "verge and walkway join up at the tunnel (deepest %.2f m at %s, highest step %.2f m)" % [worst_hole, spot, worst_lip])
	var sand := 0
	for i in 20:
		var x := map.road_transform(CoastLayout.BEACH.x + 20.0 + i * 25.0)
		if kind(ray(x * Vector3(-14.0, 6.0, 0))) == &"sand": sand += 1
	t.check(sand >= 18, "sand beside the beach stretch (%d of 20)" % sand)
	var gaps := 0
	for i in int(full / 20.0):
		var x := map.road_transform(i * 20.0)
		for side in [-11.0, 11.0]:
			if CoastLayout.within(i * 20.0, CoastLayout.TUNNEL): continue
			if ray(x * Vector3(side, 25.0, 0), 80.0).is_empty(): gaps += 1
	t.check(gaps == 0, "ground on both sides of the road (%d gaps)" % gaps)
	var drop := 0.0
	for i in range(1100, 1500, 20):
		var x := map.road_transform(i)
		drop = maxf(drop, x.origin.y - map.terrain.height(x.origin.x - 110.0, x.origin.z))
	t.check(drop > 25.0, "real cliffs above the sea (%.0f m)" % drop)

func drive() -> void:
	# 300 km/h along the beach straight, over three joints of the 100 m road pieces; ground() checks all of them
	var car := Car.new()
	car.spec = CarSpec.make(&"supercar")
	t.root.add_child(car)
	car.reset_to(map.road_transform(40.0))
	for i in 60: await t.physics_frame
	var speed := 300.0 / 3.6
	car.linear_velocity = -car.global_basis.z * speed
	for w in car.wheels: w.omega = speed / car.spec.wheel_radius
	car.powertrain.gear = 6
	var lost := 0
	var bump := 0.0
	var went := 0.0
	var before := [0.0, 0.0, 0.0, 0.0]
	for i in 480:
		var d := map.curve.get_closest_offset(car.global_position)
		var aim := map.road_transform(d + 45.0).origin
		var side := car.global_basis.x.dot((aim - car.global_position).normalized())
		car.steer = clampf(side * 6.0, -1.0, 1.0)
		car.throttle = 0.8
		await t.physics_frame
		went += car.linear_velocity.length() / 120.0
		for k in 4:
			var w: Car.Wheel = car.wheels[k]
			if not w.contact: lost += 1
			if i > 10: bump = maxf(bump, absf(w.compression - before[k]))
			before[k] = w.compression
	t.check(went > 280.0, "covers three joints of the road (%.0f m)" % went)
	t.check(lost == 0, "wheels never leave the road at 300 km/h (%d ticks)" % lost)
	t.check(bump < 0.02, "no bump at the joints (%.3f m)" % bump)
	car.queue_free()

## Cars running along the road's edge into and out of the tunnel, against its walkway, and into arrow boards.
func edges() -> void:
	for kmh in [108.0, 162.0]:
		var runs := []
		for mouth in [CoastLayout.TUNNEL.x, CoastLayout.TUNNEL.y]:
			for id in CarSpec.IDS.filter(func(x): return not CarSpec.make(x).bike):
				for side in [-5.9, -5.3, 5.3, 5.9]: runs.append([id, mouth - 30.0, side, side, 65.0])
		await along(runs, kmh, "past the tunnel mouths at the road's edge")
		runs = []
		for id in CarSpec.IDS.filter(func(x): return not CarSpec.make(x).bike):
			for s in [-1.0, 1.0]: runs.append([id, 1650.0, s * 3.8, s * 6.3, 60.0])
		await along(runs, kmh, "drifting onto the walkway inside")
	# a car scraping along catches where one solid ends and the next begins, so there must be no such joint
	var space := map.get_world_3d().direct_space_state
	for part in [["walkway", Vector3(6.8, 1.5, 0), Vector3(6.8, -0.5, 0)], ["wall", Vector3(5.0, 1.5, 0), Vector3(9.0, 1.5, 0)]]:
		for s in [-1.0, 1.0]:
			var solids := {}
			for d in range(int(CoastLayout.TUNNEL.x) + 15, int(CoastLayout.TUNNEL.y) - 15, 5):
				var at := map.road_transform(d)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at * (part[1] * Vector3(s, 1, 1)), at * (part[2] * Vector3(s, 1, 1)), 1))
				solids[hit.get("collider")] = true
			t.check(solids.size() == 1 and not solids.has(null), "the tunnel's %s %s is one solid from end to end (%d)" % ["left" if s < 0 else "right", part[0], solids.size()])
	var boards := []
	for x: Transform3D in map.roadside.signs:
		var d: float = map.curve.get_closest_offset(x.origin)
		var side: float = (map.road_transform(d).affine_inverse() * x.origin).x
		if side < 0.0 and CoastLayout.within(d, RoadBuilder.RAIL + Vector2(-20, 20)) or boards.size() >= 12: continue     # behind the guard rail
		if not boards.is_empty() and absf(d - 14.0 - boards[-1][1]) < 100.0: continue
		for id in CarSpec.IDS.filter(func(x): return not CarSpec.make(x).bike): boards.append([id, d - 14.0, side, side, 18.0])
	await along(boards, 90.0, "through an arrow board")

## runs: [car, start, sideways at the start, sideways at the end, metres to go]. All at once; the cars pass through each other.
func along(runs: Array, kmh: float, what: String) -> void:
	var cars: Array[Car] = []
	for r in runs:
		var car := Car.new()
		car.spec = CarSpec.make(r[0])
		t.root.add_child(car)
		car.collision_layer = 0
		car.add_to_group(&"cars")
		car.reset_to(map.road_transform(r[1]) * Transform3D(Basis.IDENTITY, Vector3(r[2], 0.2, 0)))
		car.linear_velocity = -car.global_basis.z * kmh / 3.6
		for w in car.wheels: w.omega = kmh / 3.6 / car.spec.wheel_radius
		car.powertrain.gear = 3
		cars.append(car)
	var slowest := 1e9
	var tilt := 1.0
	var bad := {}
	var done := {}
	for tick in int(runs[0][4] / (kmh / 3.6) * 120.0):
		for i in cars.size():
			var car := cars[i]
			var gone: float = fposmod(map.curve.get_closest_offset(car.global_position) - runs[i][1], map.length())
			if gone > runs[i][4] and gone < 1000.0: done[i] = true
			if done.has(i) or tick < 3: continue     # the first ticks have no speed reading yet
			var x := lerpf(runs[i][2], runs[i][3], clampf(gone / (runs[i][4] * 0.6), 0.0, 1.0))
			var aim := map.road_transform(runs[i][1] + gone + 12.0) * Vector3(x, 0, 0)
			car.steer = clampf(car.global_basis.x.dot((aim - car.global_position).normalized()) * 5.0, -1.0, 1.0)
			car.throttle = clampf((kmh / 3.6 - car.speed_mps) * 0.3, 0.0, 1.0)
			slowest = minf(slowest, car.speed_mps * 3.6)
			tilt = minf(tilt, car.global_basis.y.y)
			if car.speed_mps * 3.6 < kmh * 0.75 or car.global_basis.y.y < 0.85: bad["%s %.1f m at %.0f" % [runs[i][0], runs[i][2], runs[i][1]]] = true
		await t.physics_frame
	t.check(bad.is_empty(), "%d cars %s at %.0f km/h: slowest %.0f, tilt %.0f deg%s" % [cars.size(), what, kmh, slowest, rad_to_deg(acos(tilt)), "" if bad.is_empty() else "; bad: " + ", ".join(bad.keys().slice(0, 6))])
	for car in cars: car.queue_free()
	await t.physics_frame

func rescue() -> void:
	if is_instance_valid(map): map.queue_free()
	await t.physics_frame
	var game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"coast"
	t.root.add_child(game)
	map = game.track
	for i in 5: await t.physics_frame
	game.start(&"supercar")
	game.car.reset_to(Transform3D(Basis.IDENTITY, Vector3(-600, 6, -800)))
	for i in 240: await t.physics_frame
	var d: float = map.curve.get_closest_offset(game.car.global_position)
	t.check(game.car.global_position.distance_to(map.road_transform(d).origin) < 3.0, "a car in the sea is back on the road in 2 s")
	var mid := (CoastLayout.TUNNEL.x + CoastLayout.TUNNEL.y) * 0.5
	var road := map.road_transform(mid)
	game.car.global_transform = Transform3D(Basis(Vector3.BACK, PI), road * Vector3(2, 1.5, 0))
	game.reset_car()
	for i in 120: await t.physics_frame
	var c = game.car
	t.check(absf(c.global_position.y - road.origin.y - c.spec.cg_height) < 0.1, "reset in the tunnel lands on the road, not the roof")
	t.check(-c.global_basis.z.dot(road.basis.z) < -0.98 or c.global_basis.z.dot(road.basis.z) > 0.98, "and faces along the lap")
	var up := PhysicsRayQueryParameters3D.create(c.global_position + Vector3.UP * 1.5, c.global_position + Vector3.UP * 40.0, 1)
	t.check(not map.get_world_3d().direct_space_state.intersect_ray(up).is_empty(), "the tunnel has a roof")
	t.check(map.recover(Vector3(NAN, 0, 0)).is_equal_approx(map.spawn), "a car with no valid position goes back to the start")
	game.queue_free()
	await t.physics_frame
