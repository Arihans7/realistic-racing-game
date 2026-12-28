extends RefCounted
## What the car sounds like on each kind of ground, and the engines cut from recordings.

func run(t, _args) -> void:
	# loose ground is rumble and crunch: hissing or bubbling high notes sound like water
	for id in ["roll_gravel", "roll_dirt", "roll_grass", "skid_loose"]:
		var path := "res://assets/audio/sfx/%s.wav" % id
		if not ResourceLoader.exists(path):
			t.check(false, "there is a sound %s" % id)
			continue
		var low := low_share(path)
		t.check(low > 0.6, "%s is mostly rumble and crunch (%d%% below 1000 Hz)" % [id, roundi(low * 100)])
	var game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"test"
	t.root.add_child(game)
	for i in 10: await t.physics_frame
	game.start(&"gt")
	game.controls.set_physics_process(false)
	var a = game.car.get_children().filter(func(c): return c is EngineAudio)[0]
	# x of the lanes on the test track, and what should be heard there
	for spot in [["gravel", -136, "roll_gravel"], ["mud", -162, "roll_dirt"], ["sand", -188, "roll_dirt"], ["grass", -60, "roll_grass"], ["tarmac", 0, "roll_tarmac"]]:
		game.car.reset_to(Transform3D(Basis.IDENTITY, Vector3(spot[1], 0.03, -430)))
		for i in 20: await t.physics_frame
		game.car.linear_velocity = Vector3(0, 0, -25)
		for w in game.car.wheels: w.omega = 25.0 / game.car.spec.wheel_radius
		for i in 8: await t.physics_frame
		await t.process_frame
		var loudest := ""
		for id in a._layers:
			if id.begins_with("roll_") and (loudest == "" or a._layers[id].volume_db > a._layers[loudest].volume_db): loudest = id
		t.check(loudest == spot[2] and a._layers[loudest].volume_db > -20.0, "%s sounds like %s (%.0f dB)" % [spot[0], loudest, a._layers[loudest].volume_db])
		t.check(a._layers[loudest].pitch_scale > 0.8 and a._layers[loudest].pitch_scale < 1.25, "at a natural pitch (%.2f)" % a._layers[loudest].pitch_scale)
	game.queue_free()
	await recorded(t, &"gt", "V6", true)
	await recorded(t, &"supercar", "V12", false)
	await recorded(t, &"rally", "V8", true)
	await recorded(t, &"offroad", "V8", true)
	await recorded(t, &"s1000rr", "four in line", false)
	await recorded(t, &"ninja", "four in line", true)
	await blower(t)

## The engine is cut from a real car of the same kind.
func recorded(t, id: StringName, kind: String, turbo: bool) -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"test"
	t.root.add_child(game)
	for i in 10: await t.physics_frame
	game.start(id)
	game.controls.set_physics_process(false)
	var a = game.car.get_children().filter(func(c): return c is EngineAudio)[0]
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/engines/%s/loops.json" % id))
	t.check(info.get("recorded", false) and a._on.size() == info.on.size() and a._off.size() == info.off.size() and info.on.size() >= 10, "%s plays %d + %d loops cut from a real car" % [id, a._on.size(), a._off.size()])
	var spec: CarSpec = game.car.spec
	t.check(spec.engine_name.contains(kind) and (spec.turbo_share > 0.0) == turbo and absf(info.on[-1] - spec.limiter_rpm) < (650.0 if spec.bike else 250.0), "and has the same engine and rev limit (%s, %d rpm)" % [spec.engine_name, spec.limiter_rpm])
	for part in [0.02, 0.3, 0.65, 0.98]:
		var rpm: float = lerpf(spec.idle_rpm, spec.limiter_rpm, part)
		a.car.powertrain.omega_e = rpm / Powertrain.RPM
		a._rpm = rpm
		a._load = 0.5
		a._process(0.0)
		var on := 0.0
		var off := 0.0
		for p in a._on: on += db_to_linear(p.volume_db)
		for p in a._off: off += db_to_linear(p.volume_db)
		t.check(on > 0.15 and off > 0.15, "both throttle and coasting loops sound at %d rpm (%.2f, %.2f)" % [rpm, on, off])
	game.queue_free()

## The Ninja's supercharger whistles with the revs and chirps when the throttle shuts under pressure.
func blower(t) -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"test"
	t.root.add_child(game)
	for i in 10: await t.physics_frame
	game.start(&"ninja")
	game.controls.set_physics_process(false)
	var a = game.car.get_children().filter(func(c): return c is EngineAudio)[0]
	var level := []
	for rpm in [3000.0, 12000.0]:
		a.car.powertrain.omega_e = rpm / Powertrain.RPM
		a._rpm = rpm
		a._load = 1.0
		a.car.powertrain.engine_load = 1.0
		a._process(0.0)
		level.append([a._layers.blower.volume_db, a._layers.blower.pitch_scale * 4000.0])
	t.near(level[1][1], 11000.0, 0.02, "supercharger whistle at 12,000 rpm, Hz")
	t.check(level[1][0] > level[0][0] + 12.0, "louder with the revs (%.0f to %.0f dB)" % [level[0][0], level[1][0]])
	a.car.throttle = 1.0
	a._process(0.01)
	var chirps := func() -> bool: return a._shots.any(func(p): return p.stream != null and p.stream.resource_path.contains("chirp"))
	t.check(not chirps.call(), "quiet while the throttle is open")
	for i in 12:       # as the controls let go: within a tenth of a second
		a.car.throttle = maxf(0.0, a.car.throttle - 0.1)
		a._process(1.0 / 120.0)
	t.check(chirps.call(), "and chirps when the throttle shuts")
	game.queue_free()

## Share of the sound's power below about 1000 Hz. Reads the file itself, the game's own copy is compressed.
func low_share(path: String) -> float:
	var d := FileAccess.get_file_as_bytes(path)
	var rate := d.decode_u32(24)
	var k := 1.0 - exp(-TAU * 1000.0 / rate)
	var a := 0.0
	var b := 0.0
	var low := 0.0
	var all := 0.0
	for i in range(44, mini(d.size() - 2, 44 + 2 * rate * 3), 2):     # 16 bit, one channel
		var x := d.decode_s16(i) / 32768.0
		a += (x - a) * k
		b += (a - b) * k
		low += b * b
		all += x * x
	return low / maxf(all, 1e-9)
