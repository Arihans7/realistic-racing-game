extends SceneTree
## Close pictures of the exhaust flame. godot --path . --resolution 1280x720 --windowed -s tests/flame_shots.gd -- <out_dir> <weather> <seconds after the pop, with commas> <car> [car ...]
var game

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 60
	game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"test"
	root.add_child(game)
	for i in 20: await process_frame
	game.weather.choose(StringName(a[1]), 0.0)
	Components.set_on(&"motion_blur", false)
	for id in a.slice(3):
		game.start(StringName(id))
		game.hud.visible = false
		game.controls.set_physics_process(false)
		for i in 90: await physics_frame
		var c = game.car
		var pipe: Vector3 = c.spec.exhaust if c.spec.exhaust != Vector3.ZERO else Vector3(c.spec.size.x * 0.17, 0.33 - c.spec.cg_height, c.spec.size.z * 0.5)
		var fx = c.find_children("*", "CarEffects", true, false)[0]
		game.camera.set_process(false)
		game.camera.fov = 40
		game.camera.near = 0.05
		for view in [["close", Vector3(1.15, 0.35, 1.0)], ["back", Vector3(0.35, 0.55, 3.0)]]:
			game.camera.global_position = c.global_transform * (pipe + view[1])
			game.camera.look_at(c.global_transform * (pipe + Vector3(0, 0, 0.15)))
			for i in 30: await process_frame
			seed(3)
			fx.flame(1.0)
			for age in a[2].split(","):
				for f in fx._flames._used:
					f.held = true
					f.age = float(age)
				for i in 3: await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg("%s/flame_%s_%s_%s_%s.jpg" % [a[0], id, view[0], a[1], age], 0.93)
			for f in fx._flames._used: f.age = 9.0
			for i in 3: await process_frame
	quit()
