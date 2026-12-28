extends SceneTree
## Every component switch must change the picture (or the draw count) at a place where it matters. Needs a real window.
## godot --path . --resolution 1280x720 --windowed -s tests/switches.gd
## Where each one shows best: metres round the lap, right, up, look right, look up (degrees), field of view.
const SPOTS := {&"light_baking": [1720, 0, 2, 0, 0, 60], &"occlusion_culling": [1720, 0, 2, 0, 0, 60], &"wave_shader": [1000, -45, 25, -75, -12, 60], &"billboard_imposters": [4900, 4, 9, 30, -2, 14],
	&"soft_shadows": [3300, 3, 2, -20, -6, 60], &"ambient_occlusion": [4300, -13, 1.2, 0, -25, 40], &"object_pooling": [3300, 2.5, 2, 0, -12, 40],
	&"atmospheric_scattering": [1000, -45, 40, 20, -4, 50], &"weather_effects": [3300, 0, 2, 0, 2, 60], &"wet_reflections": [3300, 0, 1.6, 0, -8, 60], &"volumetric_light": [2150, -9, 3, -60, 0, 60], &"traffic": [3300, 0, 2, 0, -3, 60]}
const W := 192
const H := 108
var game
var cam := Camera3D.new()

## The mean of eight frames, so the shimmer of upscaling and fog averages out.
func grab() -> PackedFloat32Array:
	var sum := PackedFloat32Array()
	sum.resize(W * H * 3)
	for i in 24: await process_frame
	for k in 8:
		for i in 3: await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.resize(W, H, Image.INTERPOLATE_BILINEAR)
		img.convert(Image.FORMAT_RGB8)
		var raw := img.get_data()
		for i in raw.size(): sum[i] += raw[i] / (255.0 * 8.0)
	return sum

## Leaves glow when the sun stands behind them.
func behind_a_tree(near: Vector3) -> void:
	var best := Vector3(1e6, 0, 0)
	for x: Transform3D in game.track.scatter.spots[&"tree_a"]:
		if x.origin.distance_to(near) < best.distance_to(near): best = x.origin
	var sun: Vector3 = (game.track.light.sun.global_basis.z * Vector3(1, 0, 1)).normalized()
	var at := best - sun * 7.0
	cam.global_position = Vector3(at.x, game.track.terrain.height(at.x, at.z) + 1.6, at.z)
	cam.look_at(best + Vector3.UP * 3.0)

## Share of the picture that visibly changed.
func change(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var n := 0
	for i in W * H:
		if absf(a[i * 3] - b[i * 3]) + absf(a[i * 3 + 1] - b[i * 3 + 1]) + absf(a[i * 3 + 2] - b[i * 3 + 2]) > 0.015: n += 1
	return n / float(W * H)

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 40: await process_frame
	game.start(&"supercar")
	game.controls.set_physics_process(false)
	game.hud.visible = false
	game.car.visible = false   # its shiny paint shimmers more than some of the changes looked for
	root.add_child(cam)
	cam.far = 6000.0
	var bad := 0
	var only := OS.get_cmdline_user_args()      # names to look at; none: all
	for id: StringName in Components.ids():
		if not only.is_empty() and not String(id) in only: continue
		if id in [&"motion_blur", &"particles"]: continue   # these need movement: see gpu_check.gd and test_soak.gd
		var v: Array = SPOTS.get(id, [3300, 0, 2, 0, 2, 60])
		var x: Transform3D = game.track.road_transform(v[0])
		var wet := id in [&"weather_effects", &"wet_reflections"]
		game.weather.choose(&"rain" if wet else &"sunset", 0.0)
		game.car.visible = id == &"wet_reflections"      # something to mirror
		game.car.reset_to(game.track.road_transform(v[0] + 9.0) if id == &"wet_reflections" else x)
		cam.global_position = x * Vector3(v[1], v[2], 0)
		cam.global_basis = Basis(Vector3.UP, x.basis.get_euler().y - deg_to_rad(v[3])) * Basis(Vector3.RIGHT, deg_to_rad(v[4]))
		cam.fov = v[5]
		if id == &"subsurface_scattering": behind_a_tree(x.origin)
		cam.make_current()
		if id == &"object_pooling":
			var marks: SkidMarks = get_first_node_in_group(&"skid_marks")
			for i in 60: marks.lay(1, game.track.road_transform(3304 + i * 0.5) * Vector3(2.5, 0, 0), Vector3.UP, 0.3, 1.0, false)
		if id == &"traffic":
			game.track.traffic.make_room()
			for i in 4:
				var c: TrafficCar = game.track.traffic.cars[i]
				c.place(game.track, 3300.0 + 14.0 + i * 8.0, 1 if i % 2 == 0 else -1)
				c.driver.v = 0.0
				c.driver.wish = 0.01
		for i in 50: await process_frame
		paused = true    # wind, clouds and waves stand still, so only the switch can change the picture
		for i in 40: await process_frame
		var a := await grab()
		var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var still := change(a, await grab())
		Components.set_on(id, false)
		var off := change(a, await grab())
		var fewer := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) - draws
		Components.set_on(id, true)
		paused = false
		var good := off > still * 2.0 + 0.002 if id != &"occlusion_culling" else fewer > 50
		if not good: bad += 1
		print("  %s %-24s changes %5.1f%% of the picture (moving by itself %.1f%%), draws %+d" % ["ok   " if good else "FAIL ", id, off * 100.0, still * 100.0, fewer])
	print("RESULT switches: %d failed" % bad)
	quit(bad)
