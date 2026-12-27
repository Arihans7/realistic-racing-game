extends RefCounted
## Loads the real game scene and drives it.
## `-- game <car id>` drives one car, `-- game rest` checks everything else, no argument does both.
func run(t, args) -> void:
	var part: String = args[0] if args.size() > 0 else "all"
	var game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"test"
	t.root.add_child(game)
	for i in 10: await t.physics_frame
	t.check(game.hud.menu_open and not game.controls.enabled, "opens on the garage menu, controls off")
	for id in CarSpec.IDS:
		if part != "all" and part != id: continue
		game.start(id)
		await t.physics_frame
		game.controls.set_physics_process(false)
		for i in 600:
			game.controls.apply(1.0 / 120.0, 1.0, 0.0, 0.0, 0.0, 0.0)
			await t.physics_frame
		t.check(game.car.speed_mps > 12.0 and game.car.wheels[0].surface == &"tarmac", "%s drives off on tarmac (%.0f km/h in 5 s)" % [id, game.car.speed_mps * 3.6])
		var a = game.car.get_children().filter(func(c): return c is EngineAudio)[0]
		var heard := 0
		for p in a._on + a._off: heard += int(p.playing and p.volume_db > -40.0)
		t.check(heard >= 2, "%s engine is audible (%d voices)" % [id, heard])
	if part != "all" and part != "rest":
		game.queue_free()
		return
	if part == "rest": game.start(&"offroad")
	var b := EngineAudio.blend(3000.0, [1000.0, 2000.0, 4000.0])
	t.near(b[1] + b[2], 1.0, 0.001, "engine loop weights add up")
	game.car.global_transform = Transform3D(Basis(Vector3.BACK, PI), Vector3(30, 3, -300))
	for i in 60: await t.physics_frame
	game.reset_car()
	for i in 120: await t.physics_frame
	t.check(game.car.global_basis.y.y > 0.99 and absf(game.car.global_position.x) < 2.0, "reset puts a flipped car upright on the road")
	game.car.throttle = 1.0
	game.car.steer = 1.0
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	t.check(game.car.throttle == 0.0 and game.car.steer == 0.0 and not game.controls.enabled, "switching window releases the controls")
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	t.check(game.controls.enabled, "coming back restores them")
	for spot in [["wet", -110], ["gravel", -136], ["mud", -162], ["sand", -188], ["grass", -60]]:
		game.car.reset_to(Transform3D(Basis.IDENTITY, Vector3(spot[1], 0.03, -430)))
		for i in 30: await t.physics_frame
		t.check(game.car.wheels[0].surface == StringName(spot[0]), "%s lane is %s" % [spot[0], game.car.wheels[0].surface])
	game.queue_free()
