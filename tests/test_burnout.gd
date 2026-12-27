extends RefCounted
## Burnout before the start: gas and brake together at a standstill hold the front wheels and spin the rear ones.
## `-- burnout <car id>` the driving, `-- burnout game` smoke, marks, sound and the tyre display.

const H := 1.0 / 120.0
var t
var c

func run(tree, args) -> void:
	t = tree
	c = load("res://tests/test_car.gd").new()
	c.t = t
	if args.size() > 0 and args[0] == "game": await in_game()
	else: await driving(StringName(args[0]) if args.size() > 0 else &"gt")

func rear(car: Car, what: String) -> float:
	var sum := 0.0
	for w in car.wheels.slice(2): sum += float(w.get(what))
	return sum / (car.wheels.size() - 2)

func pedals(car: Car, gas: float, stop: float, seconds: float) -> void:
	car.throttle = gas
	car.brake = stop
	await c.tick(roundi(seconds / H))

## Seconds from the brake's release to 100 km/h, and the front axle's largest share of the pull on the way.
func launch(car: Car) -> Array:
	car.throttle = 1.0
	car.brake = 0.0
	var time := 0.0
	var front := 0.0
	while car.speed_mps < 100 / 3.6 and time < 15.0:
		await c.tick()
		time += H
		var f := car.wheels[0].fx + car.wheels[1].fx
		var r := rear(car, "fx") * (car.wheels.size() - 2)
		if time > 0.3 and f + r > 1000.0: front = maxf(front, f / (f + r))
	return [time, front]

func driving(id: StringName) -> void:
	var car: Car = await c.spawn(id)
	var cold: Array = await launch(car)
	if car.spec.engine_name.contains("all-wheel") or car.spec.engine_name.contains("six-wheel"):
		t.check(cold[1] > 0.25 and cold[1] < 0.6, "the front wheels help at the start (%d%% of the pull)" % roundi(cold[1] * 100))

	# hold both pedals
	car = await c.spawn(id)
	var from := car.global_position
	await pedals(car, 1.0, 1.0, 3.0)
	t.check(car.burnout, "gas and brake together at a standstill start a burnout")
	t.check(rear(car, "slip_speed") > 6.0, "the rear wheels spin (%.0f km/h)" % (rear(car, "slip_speed") * 3.6))
	t.check(absf(car.wheels[0].omega) < 0.5 and absf(car.wheels[1].omega) < 0.5, "the front wheels stand")
	t.check(from.distance_to(car.global_position) < 2.0, "the car stays where it is (%.2f m)" % from.distance_to(car.global_position))
	t.check(car.powertrain.gear == 1, "in first gear")
	var warm := rear(car, "temp")
	t.check(warm > 65.0 and warm < 130.0, "three seconds warm the rear tyres well (%.0f degrees)" % warm)
	t.check(car.wheels[0].temp < 45.0, "the front ones stay cold (%.0f degrees)" % car.wheels[0].temp)
	t.check(TireModel.warmth(warm) > 1.04, "warm rubber grips better (%.2f)" % TireModel.warmth(warm))
	var hot: Array = await launch(car)
	t.check(not car.burnout, "letting go of the brake launches the car")
	t.check(hot[0] < cold[0], "and it is quicker than on cold tyres (%.2f s, cold %.2f s)" % [hot[0], cold[0]])

	# too long
	car = await c.spawn(id)
	await pedals(car, 1.0, 1.0, 14.0)
	t.check(rear(car, "temp") > 135.0 and rear(car, "temp") < 260.0, "too long overheats them (%.0f degrees)" % rear(car, "temp"))
	t.check(TireModel.warmth(rear(car, "temp")) < TireModel.warmth(warm) - 0.03, "and costs grip (%.2f)" % TireModel.warmth(rear(car, "temp")))
	await pedals(car, 0.0, 0.0, 60.0)
	t.check(rear(car, "temp") < 60.0, "a minute cools them down (%.0f degrees)" % rear(car, "temp"))

	# what must not change
	car = await c.spawn(id)
	await pedals(car, 0.0, 1.0, 1.0)
	t.check(car.powertrain.gear == -1, "the brake alone at a standstill still selects reverse")
	await pedals(car, 1.0, 1.0, 2.0)
	t.check(car.burnout and car.powertrain.gear == 1, "brake first, then gas, is a burnout too")
	car = await c.spawn(id)
	car.throttle = 1.0
	while car.speed_mps < 20.0: await c.tick()
	var ever := false
	car.brake = 1.0
	var waited := 0.0
	while car.speed_mps > 8.0 and waited < 6.0:
		await c.tick()
		waited += H
		ever = ever or car.burnout
	t.check(not ever and waited < 3.0, "both pedals while driving only brake (%.1f s from 72 to 29 km/h)" % waited)
	car = await c.spawn(id)
	await pedals(car, 1.0, 1.0, 2.0)
	car.reset_to(car.global_transform)
	t.check(not car.burnout and rear(car, "temp") < 45.0, "a reset gives cold tyres")

func in_game() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"test"
	t.root.add_child(game)
	for i in 10: await t.physics_frame
	game.start(&"supercar")
	game.controls.set_physics_process(false)
	for i in 60: await t.physics_frame
	var fx = game.car.get_children().filter(func(n): return n is CarEffects)[0]
	var sound = game.car.get_children().filter(func(n): return n is EngineAudio)[0]
	for i in 360:
		game.controls.apply(H, 1.0, 1.0, 0.0, 0.0, 0.0)
		await t.physics_frame
	await t.process_frame
	t.check(game.car.burnout, "both pedals of the player start it")
	t.check(fx._smoke[2].emitting and fx._smoke[3].emitting and fx._smoke[2].amount_ratio > 0.8, "thick smoke behind (%.2f)" % fx._smoke[2].amount_ratio)
	t.check(not fx._smoke[0].emitting, "none at the front")
	var burnt: int = t.get_first_node_in_group(&"skid_marks").count()
	t.check(burnt >= 2, "black patches under the spinning tyres (%d pieces)" % burnt)
	t.check(sound._layers.squeal.volume_db > -12.0, "the tyres scream (%.0f dB)" % sound._layers.squeal.volume_db)
	t.check(game.hud.tyre_note(game.car) != "", "the display says how the tyres are (%s)" % game.hud.tyre_note(game.car))
	# nothing may cover the instruments or the car
	var wide := 0.0
	for line in Hud.HELP: wide = maxf(wide, game.hud.get_theme_default_font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x)
	t.check(40.0 + wide < 1920.0 - Hud.PANEL - 10.0, "the key help ends before the instruments (%.0f of %.0f)" % [40.0 + wide, 1920.0 - Hud.PANEL])
	t.check(Hud.NOTE_AT < 0.35, "the tyre message stands above the car, not on it")
	for i in 240:
		game.controls.apply(H, 1.0, 0.0, 0.0, 0.0, 0.0)
		await t.physics_frame
	t.check(game.car.speed_mps > 12.0, "and off it goes (%.0f km/h)" % (game.car.speed_mps * 3.6))
	t.check(t.get_first_node_in_group(&"skid_marks").count() > burnt + 4, "leaving two lines of rubber (%d pieces)" % t.get_first_node_in_group(&"skid_marks").count())
	game.queue_free()
