extends SceneTree
## Real-renderer screenshots and frame times. godot --path . --resolution 1920x1080 --windowed -s tests/capture.gd -- <out_dir>
var game
var out: String

func shot(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(out + "/" + name + ".jpg", 0.9)

func drive(seconds: float, gas: float, steer := 0.0, hand := 0.0, brake := 0.0) -> void:
	for i in int(seconds * 120):
		game.controls.apply(1.0 / 120.0, gas, brake, steer, 0.0, hand)
		await physics_frame

func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"test"
	root.add_child(game)
	for i in 60: await process_frame
	await shot("menu")
	var n := 0
	for id in (CarSpec.IDS if OS.get_cmdline_user_args().size() < 2 else [&"supercar", &"offroad"]):
		game.start(id)
		game.controls.set_physics_process(false)
		await drive(1.0, 0.0)
		# front three-quarter beauty view
		game.camera.set_process(false)
		var c = game.car
		game.camera.fov = 38
		game.camera.global_position = c.global_position + Vector3(-4.6, 0.75, -6.4)
		game.camera.look_at(c.global_position + Vector3(0, -0.05, 0))
		for i in 12: await process_frame
		await shot("car_%s" % id)
		game.camera.set_process(true)
		await drive(2.5, 1.0)
		if id == &"supercar": await shot("chase")
		n += 1
	game.start(&"gt")
	game.controls.set_physics_process(false)
	game.car.tc_on = false
	game.car.esc_on = false
	game.car.reset_to(Transform3D(Basis.IDENTITY, Vector3(-170, 0.03, -110)))
	await drive(2.0, 1.0)
	await drive(1.4, 1.0, 1.0)
	await shot("drift")
	game.start(&"offroad")
	game.controls.set_physics_process(false)
	game.car.reset_to(Transform3D(Basis.IDENTITY, Vector3(-60, 0.03, -320)))
	game.camera.snap()
	await drive(3.4, 1.0)
	await shot("hill")
	game.car.reset_to(Transform3D(Basis.IDENTITY, Vector3(-136, 0.03, -330)))
	game.camera.snap()
	await drive(3.5, 1.0)
	await shot("gravel")
	# frame time while driving
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var frames := 0
	var gpu := 0.0
	var t := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t < 4000000:
		await process_frame
		frames += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
	print("FPS %.0f  gpu %.2f ms  physics %.2f ms/tick  draws %d  vram %d MB  %s" % [frames / 4.0, gpu / frames, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, RenderingServer.get_video_adapter_name()])
	quit()
