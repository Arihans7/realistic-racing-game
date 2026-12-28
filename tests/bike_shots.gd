extends SceneTree
## Pictures of the bikes. godot --path . --resolution 1280x720 --windowed -s tests/bike_shots.gd -- <out_dir> <bike> [part ...]
var game
var out: String

func shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [out, OS.get_cmdline_user_args()[1], name], 0.9)

func from(at: Vector3, look := Vector3(0, 0.05, 0), fov := 34.0) -> void:
	var c = game.car
	var flat := Basis.looking_at((-c.global_basis.z * Vector3(1, 0, 1)).normalized())
	game.camera.set_process(false)
	game.camera.near = 0.05
	game.camera.fov = fov
	var mid: Vector3 = c.get_global_transform_interpolated().origin
	game.camera.global_position = mid + flat * at
	game.camera.look_at(mid + flat * look)

func ride(seconds: float, gas: float, steer := 0.0, brake := 0.0) -> void:
	for i in int(seconds * 120):
		game.car.steer = steer
		game.car.throttle = gas
		game.car.brake = brake
		await physics_frame

func at_speed(kmh: float) -> void:
	var b = game.car
	b.reset_to(game.track.spawn)
	await physics_frame
	b.linear_velocity = -b.global_basis.z * kmh / 3.6
	for w in b.wheels: w.omega = kmh / 3.6 / w.radius
	b.powertrain.gear = clampi(int(kmh / 45.0) + 1, 1, 6)

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	var want := a.slice(2)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"test"
	root.add_child(game)
	for i in 20: await process_frame
	game.start(StringName(a[1]))
	game.hud.visible = false
	Components.set_on(&"motion_blur", false)
	game.controls.set_physics_process(false)
	await ride(1.2, 0.0)
	for p in want:
		game.camera.set_process(true)
		match p:
			"front": from(Vector3(-2.0, 0.35, -2.9))
			"side": from(Vector3(3.6, 0.25, 0.0))
			"left": from(Vector3(-3.6, 0.25, 0.0))
			"back": from(Vector3(1.7, 0.8, 2.8))
			"close": from(Vector3(-1.1, 0.75, -1.2), Vector3(0, 0.45, 0), 40.0)
			"hand": from(Vector3(-0.9, 0.75, 0.05), Vector3(-0.1, 0.35, -0.32), 34.0)
			"wheel": from(Vector3(-1.5, -0.15, -1.3), Vector3(0, -0.28, -0.72), 26.0)
			"rear": from(Vector3(1.1, 0.25, 1.9), Vector3(0.05, -0.12, 0.62), 28.0)
			"engine": from(Vector3(1.9, 0.1, -0.3), Vector3(0, -0.15, -0.05), 28.0)
			"boot": from(Vector3(-1.4, -0.1, -0.9), Vector3(-0.25, -0.42, 0.05), 28.0)
			"chest": from(Vector3(-0.9, 0.95, -1.5), Vector3(0, 0.58, 0.05), 28.0)
			"hump": from(Vector3(-0.8, 1.0, 1.7), Vector3(0, 0.55, 0.15), 30.0)
			"foot": from(Vector3(1.2, 0.0, 0.5), Vector3(0.15, -0.2, 0.25), 34.0)
			"tuck":
				await at_speed(200)
				await ride(1.3, 1.0)
				from(Vector3(3.6, 0.25, 0.0))
			"lean", "leanback", "leanside":
				await at_speed(75)
				for i in 200:
					game.car.throttle = 0.35
					game.car.steer = 0.95
					await physics_frame
				from({"lean": Vector3(1.2, 0.0, -3.6), "leanback": Vector3(0.3, 0.7, 3.8), "leanside": Vector3(3.6, 0.2, 0)}[p])
			"brake":
				await at_speed(120)
				await ride(0.8, 0.0, 0.0, 1.0)
				from(Vector3(3.6, 0.25, 0.0))
			"helmet", "helmetlean":
				game.camera.mode = ChaseCamera.Mode.COCKPIT
				await at_speed(100)
				await ride(1.2, 0.6, 0.6 if p == "helmetlean" else 0.0)
			"visor":
				game.weather.choose(&"rain", 0.0)
				game.camera.mode = ChaseCamera.Mode.COCKPIT
				await at_speed(100)
				await ride(1.5, 0.5)
			"chase":
				game.camera.mode = ChaseCamera.Mode.CHASE
				game.camera.snap()
				await at_speed(80)
				await ride(1.4, 0.8, 0.5)
			"menu":
				game.hud.visible = true
				game.open_menu()
				game.hud.selected = 5
			"fall0", "fall1":
				await at_speed(80)
				await ride(0.3, 0.0)
				game.car.fall()
				await ride(0.35 if p == "fall0" else 1.6, 0.0)
				from(Vector3(3.6, 1.2, 2.0), Vector3(0, 0, 0), 60.0)
		for i in 3: await process_frame
		if p not in ["helmet", "helmetlean", "chase"]: pass
		await shot(p)
		game.hud.visible = false
		game.hud.menu_open = false
		game.camera.mode = ChaseCamera.Mode.CHASE
		game.car.reset_to(game.track.spawn)
		await ride(0.6, 0.0)
	quit()
