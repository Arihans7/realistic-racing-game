extends SceneTree
## Screenshots round the lap. -s tests/tour.gd -- <out_dir> <map> <name=offset[,right,up,look_right,look_up,fov]> ...
## Without the extra numbers the shot is the chase camera's own view.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var game = load("res://scenes/main.tscn").instantiate()
	game.map_id = StringName(args[1])
	root.add_child(game)
	for i in 10: await process_frame
	game.start(&"supercar")
	game.controls.set_physics_process(false)
	game.hud.visible = false
	for a in args.slice(2):
		var v := a.get_slice("=", 1).split_floats(",")
		var road: Transform3D = game.track.road_transform(v[0])
		game.car.reset_to(road)
		game.camera.snap()
		game.camera.set_process(v.size() < 2)
		for i in 14: await process_frame
		if v.size() > 1:
			game.camera.fov = v[5] if v.size() > 5 else 55.0
			game.camera.global_position = road * Vector3(v[1], v[2], 0)
			game.camera.look_at(road * Vector3(v[3], v[4], -30.0))
		for i in 20: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s.jpg" % [args[0], a.get_slice("=", 0)], 0.88)
	quit()
