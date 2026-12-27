extends SceneTree
## Photographs the weathers while driving. godot --path . --resolution 1280x720 --windowed -s tests/weather_shots.gd -- <folder> <car> <weathers> [views]
## Lists are joined with commas. Views: fast, side, road, sea, cockpit, tunnel, rear.
var game
var dir := ""
const AT := {"fast": 120.0, "side": 3300.0, "road": 2300.0, "sea": 1000.0, "cockpit": 3100.0, "tunnel": 1440.0, "rear": 5000.0}

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(dir + "/%s.jpg" % name, 0.92)

func drive(offset: float, kmh: float, secs: float) -> void:
	var c: Car = game.car
	c.reset_to(game.track.road_transform(offset).translated_local(Vector3(2.0, 0, 0)))
	c.linear_velocity = -c.global_basis.z * kmh / 3.6
	for w in c.wheels: w.omega = kmh / 3.6 / c.spec.wheel_radius
	c.powertrain.gear = clampi(int(kmh / 45.0) + 1, 1, 6)
	game.camera.snap()
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < secs * 1000.0:
		var d: float = game.track.curve.get_closest_offset(c.global_position)
		var aim: Vector3 = game.track.road_transform(d + 12.0 + c.speed_mps * 0.5) * Vector3(2.0, 0, 0)
		c.steer = clampf(c.global_basis.x.dot((aim - c.global_position).normalized()) * 5.0, -1.0, 1.0)
		c.throttle = 0.5 if c.speed_mps * 3.6 < kmh else 0.0
		await physics_frame

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	dir = a[0]
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 30: await process_frame
	game.start(StringName(a[1]))
	game.controls.set_physics_process(false)
	for id in a[2].split(","):
		game.weather.choose(StringName(id), 0.0)
		for i in 20: await process_frame
		for v in (a[3].split(",") if a.size() > 3 else AT.keys()):
			game.camera.mode = {"cockpit": ChaseCamera.Mode.COCKPIT, "side": ChaseCamera.Mode.FREE, "rear": ChaseCamera.Mode.FREE}.get(v, ChaseCamera.Mode.CHASE)
			game.camera._turn = {"side": Vector2(2.4, 0.12), "rear": Vector2(0.35, 0.10)}.get(v, Vector2(0.6, 0.22))
			game.camera._turn_now = game.camera._turn
			await drive(AT[v], {"side": 70.0, "sea": 60.0, "road": 60.0, "tunnel": 100.0}.get(v, 150.0), 1.3)
			await shot("%s_%s" % [v, id])
	quit()
