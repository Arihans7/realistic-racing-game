extends SceneTree
## Photographs the car while it really drives. godot --path . -s tests/action.gd -- <out_dir> [car]
var game
var dir := ""

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(dir + "/a_%s.jpg" % name, 0.92)

func go(offset: float, kmh: float, x := 0.0, turn := 0.0) -> void:
	game.car.reset_to(game.track.road_transform(offset).translated_local(Vector3(x, 0, 0)).rotated_local(Vector3.UP, turn))
	game.car.linear_velocity = -game.car.global_basis.z * kmh / 3.6
	for w in game.car.wheels: w.omega = kmh / 3.6 / game.car.spec.wheel_radius
	game.car.powertrain.gear = clampi(int(kmh / 45.0) + 1, 1, 6)
	game.camera.snap()

func drive(secs: float, throttle: float, brake := 0.0, steer := NAN, hand := 0.0) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < secs * 1000.0:
		var c: Car = game.car
		var d: float = game.track.curve.get_closest_offset(c.global_position)
		var aim: Vector3 = game.track.road_transform(d + 12.0 + c.speed_mps * 0.5).origin
		c.steer = clampf(c.global_basis.x.dot((aim - c.global_position).normalized()) * 5.0, -1.0, 1.0) if is_nan(steer) else steer
		c.throttle = throttle
		c.brake = brake
		c.handbrake = hand
		await physics_frame

func _initialize() -> void:
	dir = OS.get_cmdline_user_args()[0]
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 60: await process_frame
	game.start(StringName(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else &"supercar")
	game.controls.set_physics_process(false)
	await go(120, 240); await drive(1.6, 1.0); await shot("fast")
	await go(1300, 110, -5.4, 0.14); await drive(0.45, 0.6, 0, 0.0); await shot("rail")
	game.car.tc_on = false; game.car.esc_on = false; game.car.abs_on = false
	await go(3300, 95); await drive(0.9, 0.2, 0, 0.9, 1.0); await drive(0.5, 1.0, 0, -0.3); await shot("drift")
	await go(4300, 90, 9.5); await drive(1.2, 1.0, 0, 0.0); await shot("dirt")
	await go(1600, 170); await drive(1.5, 0.8); await shot("tunnel")
	await go(2560, 170); await drive(1.1, 0, 1.0)
	game.camera.look_back = true
	await drive(0.3, 0, 1.0)
	game.car.find_children("*", "CarEffects", true, false)[0].flame()
	await process_frame
	await shot("brake")
	game.camera.look_back = false
	game.camera.mode = ChaseCamera.Mode.COCKPIT
	go(3100.0, 150.0)
	await drive(1.2, 0.8)
	await shot("cockpit_fast")
	go(4000.0, 170.0)
	await drive(0.8, 0.0, 1.0)
	await shot("cockpit_brake")
	game.camera.mode = ChaseCamera.Mode.CHASE
	quit()
