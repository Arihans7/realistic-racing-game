extends RefCounted
## The six-wheeler: three axles that all carry, pull and brake, and go on pulling when one hangs in the air.

var t
var c

func run(tree, _args) -> void:
	t = tree
	c = load("res://tests/test_car.gd").new()
	c.t = t
	var car: Car = await c.spawn(&"offroad")
	t.check(car.wheels.size() == 6, "six wheels (%d)" % car.wheels.size())
	if car.wheels.size() != 6: return
	t.check(CarSpec.IDS.all(func(id): return id == &"offroad" or CarSpec.make(id).wheel_count() == (2 if CarSpec.make(id).bike else 4)), "the other cars keep four, bikes have two")
	t.check(car.wheels[2].local.z > 0.0 and absf(car.wheels[4].local.z - car.wheels[2].local.z - car.spec.axle_gap) < 0.001 and car.spec.axle_gap > car.spec.wheel_radius * 2.0, "two axles behind, far enough apart for their tyres")
	var second := pair(car, 1, "load")
	var third := pair(car, 2, "load")
	t.check(absf(second - third) < (second + third) * 0.08, "both rear axles carry the same (%.0f and %.0f N)" % [second, third])

	# pulling away
	car.throttle = 1.0
	await c.tick(180)
	var pull := [pair(car, 0, "fx"), pair(car, 1, "fx"), pair(car, 2, "fx")]
	var all: float = pull[0] + pull[1] + pull[2]
	t.check(all > 5000.0 and pull.all(func(f): return f > all * 0.15), "all three axles pull (%.0f, %.0f, %.0f N)" % pull)
	# braking
	while car.speed_mps < 15.0: await c.tick()
	car.throttle = 0.0
	car.brake = 1.0
	await c.tick(30)
	t.check([0, 1, 2].all(func(a): return pair(car, a, "fx") < -1500.0), "all three axles brake (%.0f, %.0f, %.0f N)" % [pair(car, 0, "fx"), pair(car, 1, "fx"), pair(car, 2, "fx")])

	# the last axle over an edge: the locks keep it in step with the others instead of letting it spin
	car = await c.spawn(&"offroad", 0.0, 0.0, true)
	var ground: StaticBody3D = c.root.get_child(0)
	ground.position.z = -10000.0 + (car.wheels[2].local.z + car.wheels[4].local.z) * 0.5
	for i in 240: await c.tick()
	t.check(not car.wheels[4].contact and not car.wheels[5].contact and car.wheels[2].contact, "the last axle hangs over an edge")
	t.check(car.linear_velocity.length() < 0.1 and car.global_basis.y.y > 0.98, "and the car still stands on the other two (%.2f m/s)" % car.linear_velocity.length())
	car.powertrain.use_low_range = true
	car.handbrake = 0.0
	car.throttle = 0.5
	var worst := 0.0
	for i in 240:
		await c.tick()
		if car.wheels[4].contact: break
		if i > 20: worst = maxf(worst, absf(car.wheels[4].omega - car.wheels[2].omega))
	t.check(worst < 1.0, "the hanging axle turns with the others (%.2f rad/s apart)" % worst)
	t.check(car.speed_mps > 0.5, "and the car drives on (%.1f m/s)" % car.speed_mps)
	c.root.queue_free()

	# what the player sees
	var game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"test"
	t.root.add_child(game)
	for i in 5: await t.physics_frame
	game.start(&"offroad")
	for i in 5: await t.physics_frame
	var fx = game.car.get_children().filter(func(n): return n is CarEffects)[0]
	t.check(fx._smoke.size() == 6 and fx._stones.size() == 6, "every wheel throws its own dust and stones")
	var places := {}
	for i in 6: places[game.hud.tread(i, 6)] = true
	t.check(places.size() == 6 and places.keys().all(func(r): return Rect2(0, 0, 76, 150).encloses(r)), "the display shows six treads")
	game.queue_free()

func pair(car: Car, axle: int, what: String) -> float:
	return float(car.wheels[axle * 2].get(what)) + float(car.wheels[axle * 2 + 1].get(what))
