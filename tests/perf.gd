extends SceneTree
## GPU time at lap points, then the price of each component at the worst one. Under a minute.
## godot --path . --resolution 1920x1080 --windowed -s tests/perf.gd -- [preset] [map] [car] [weather] [short: without the price list]
var game
var rid: RID

func measure(secs := 1.0) -> Vector2:
	for i in 20: await process_frame
	var g: Array[float] = []
	var t := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t < secs * 1e6:
		await process_frame
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	g.sort()
	return Vector2(g[g.size() / 2], g[int(g.size() * 0.95)])

func place(f: float) -> void:
	game.car.reset_to(game.track.road_transform(f * game.track.length()))
	game.camera.snap()
	crowd()
	for i in 30: await process_frame

## The dearest traffic there can be: everybody close to the player, both ways.
func crowd() -> void:
	var traffic: Traffic = game.track.traffic
	if traffic == null or traffic.cars.is_empty(): return
	traffic.make_room()
	var at: float = game.track.curve.get_closest_offset(game.car.global_position)
	for i in traffic.cars.size():
		var c := traffic.cars[i]
		c.set_road(false)
		c.place(game.track, fposmod(at + 14.0 + i * 9.0, game.track.length()), 1 if i % 2 == 0 else -1)
		c.driver.v = 0.0
		c.driver.wish = 0.01

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = load("res://scenes/main.tscn").instantiate()
	if args.size() > 1: game.set("map_id", StringName(args[1]))
	root.add_child(game)
	for i in 60: await process_frame
	game.start(StringName(args[2]) if args.size() > 2 else &"supercar")
	game.controls.set_physics_process(false)
	if args.size() > 0: GraphicsPreset.apply(StringName(args[0]), root, game.track.light.env)
	if args.size() > 3: game.weather.choose(StringName(args[3]), 0.0)
	rid = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await measure(2.5)   # let the graphics card reach its working clock speed
	var worst := 0.0
	var worst_ms := 0.0
	for f in [0.03, 0.28, 0.41, 0.53, 0.65, 0.78]:
		await place(f)
		var m := await measure()
		print("lap %.2f   median %5.2f ms   p95 %5.2f   draws %d   vram %d MB" % [f, m.x, m.y, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
		if m.x > worst_ms:
			worst_ms = m.x
			worst = f
	await place(worst)
	var base := await measure()
	for id in Components.ids() if args.size() < 5 else []:
		Components.set_on(id, false)
		var m := await measure(0.9)
		Components.set_on(id, true)
		if id == &"traffic": crowd()
		print("  %-24s costs %5.2f ms" % [id, base.x - m.x])
	var again := await measure()
	print("WORST %.2f ms at lap %.2f, repeat %.2f ms, %s" % [base.x, worst, again.x, "reliable" if absf(again.x - base.x) < base.x * 0.05 else "UNRELIABLE, run again"])
	# what the player feels: whole frames, with everything the graphics timer above leaves out (the car's reflection, the processor)
	var f: Array[float] = []
	for i in 400:
		var t0 := Time.get_ticks_usec()
		await process_frame
		f.append((Time.get_ticks_usec() - t0) / 1000.0)
	f.sort()
	print("frames over 200 ms: %d (something else on the computer holds the picture up if this is not 0)" % f.filter(func(x): return x > 200.0).size())
	print("WHOLE FRAMES at lap %.2f: median %.2f ms, 95%% under %.2f ms, 99%% under %.2f ms, %s" % [worst, f[200], f[380], f[396], "smooth" if f[380] < 16.7 else "STUTTER"])
	if args.size() > 3:      # the sky is drawn anew all the time while the weather changes
		game.weather.choose(&"sunset" if args[3] != "sunset" else &"rain", 5.0)
		var g: Array[float] = []
		f.clear()
		while game.weather.busy():
			var t0 := Time.get_ticks_usec()
			await process_frame
			f.append((Time.get_ticks_usec() - t0) / 1000.0)
			g.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		f.sort()
		g.sort()
		print("WHILE CHANGING: graphics %.2f ms, frames median %.2f ms, 95%% under %.2f ms, longest %.1f ms" % [g[g.size() / 2], f[f.size() / 2], f[int(f.size() * 0.95)], f[-1]])
	var t := Time.get_ticks_usec()
	for i in 600: game.car._physics_process(1.0 / 120.0)
	print("car physics %.2f ms per tick (120 ticks a second)" % ((Time.get_ticks_usec() - t) / 600000.0))
	if game.track.traffic:
		t = Time.get_ticks_usec()
		for i in 600: game.track.traffic.advance(1.0 / 120.0)
		print("traffic %.2f ms per tick (limit 0.6)" % ((Time.get_ticks_usec() - t) / 600000.0))
	quit()
