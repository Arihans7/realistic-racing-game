extends RefCounted
## The four weathers. `-- weather table|change|...`, no argument does all.
var t

func run(tree, args) -> void:
	t = tree
	var part: String = args[0] if args.size() > 0 else "all"
	for p in ["table", "change", "maps", "grip", "air", "road", "screen", "sea", "sound", "game", "wash", "sky"]:
		if part in ["all", p]: await call(p)

func table() -> void:
	t.check(Weather.IDS == [&"sunset", &"sunny", &"rain", &"dust"], "sunset, sunny, rain and dust")
	var keys: Array = Weather.TABLE[&"sunset"].keys()
	for id in Weather.IDS:
		var w: Dictionary = Weather.TABLE[id]
		t.check(w.keys() == keys and Weather.NAMES.has(id), "%s sets every number" % id)
		var photo := WorldLight.sun_basis(load(w.sky)).z
		t.check(id == &"rain" or photo.angle_to(w.sun_at) < deg_to_rad(2.0), "%s: the sun stands where the photo shows it (%.1f degrees off)" % [id, rad_to_deg(photo.angle_to(w.sun_at))])
	var up := func(id): return rad_to_deg(asin(WorldLight.to_sun(Weather.TABLE[id]).y))
	t.check(up.call(&"sunset") > 4.0 and up.call(&"sunset") < 12.0 and up.call(&"sunny") > 40.0, "low sun at sunset (%.0f degrees), high sun when sunny (%.0f)" % [up.call(&"sunset"), up.call(&"sunny")])
	t.check(Weather.TABLE[&"rain"].sun_energy == 0.0 and Weather.TABLE[&"rain"].wet == 1.0 and Weather.TABLE[&"rain"].rain == 1.0, "rain: no sun, everything wet")
	t.check(Weather.IDS.filter(func(id): return Weather.TABLE[id].dust > 0.0) == [&"dust"], "only dust is dusty")
	t.check(Weather.IDS.filter(func(id): return Weather.TABLE[id].wet > 0.0) == [&"rain"], "only rain is wet")
	var see := func(id): return 3.9 / maxf(Weather.TABLE[id].haze, 1e-6)     # metres until contrast falls to 2 %
	t.check(see.call(&"dust") > 350.0 and see.call(&"dust") < 900.0 and see.call(&"rain") > 1000.0 and see.call(&"rain") < 3500.0, "you see %.0f m in dust, %.0f m in rain" % [see.call(&"dust"), see.call(&"rain")])

func open(map: StringName) -> Node:
	var game = load("res://scenes/main.tscn").instantiate()
	game.map_id = map
	t.root.add_child(game)
	for i in 3: await t.process_frame
	return game

func same(a: Dictionary, b: Dictionary) -> bool:
	for k in a:
		if a[k] is float and absf(a[k] - b[k]) > 0.0001: return false
		if a[k] is Color and not (a[k] as Color).is_equal_approx(b[k]): return false
	return true

func change() -> void:
	var game = await open(&"test")
	var w: Weather = game.weather
	w.set_process(false)     # the test moves time itself
	w.choose(&"sunny", 0.0)
	t.check(not w.busy() and same(w.now, Weather.TABLE[&"sunny"]), "without a time the change is immediate")
	Components.set_on(&"soft_shadows", false)
	Components.set_on(&"volumetric_light", false)
	w.choose(&"rain", 4.0)
	for i in 20: w._process(0.1)
	t.check(w.busy() and w.now.wet > 0.2 and w.now.wet < 0.8, "halfway it is half wet (%.2f)" % w.now.wet)
	var before := w.now.duplicate(true)
	var sky := [game.track.light.sky_a, game.track.light.sky_b, game.track.light.sky_t]
	w.choose(&"dust", 4.0)
	t.check(same(w.now, before) and sky == [game.track.light.sky_a, game.track.light.sky_b, game.track.light.sky_t], "another choice goes on from there, without a jump")
	w._process(0.016)
	t.check(absf(w.now.wet - before.wet) < 0.02 and absf(game.track.light.sky_t - sky[2]) < 0.05, "also in the next picture")
	for i in 120: w._process(0.1)
	t.check(not w.busy() and same(w.now, Weather.TABLE[&"dust"]) and w.id == &"dust", "and ends exactly on dust")
	w.choose(&"sunny", 4.0)
	w._process(60.0)
	w._process(60.0)
	w._process(60.0)
	t.check(not w.busy() and same(w.now, Weather.TABLE[&"sunny"]), "a very long picture does not overshoot")
	w.choose(&"rain", 0.0)
	var light: WorldLight = game.track.light
	t.check(not light.sun.visible, "in the rain the sun lamp is off")
	t.check(not light.sun.shadow_enabled and not light.env.volumetric_fog_enabled, "what is switched off on F1 stays off in every weather")
	w.choose(&"sunny", 0.0)
	t.check(light.sun.visible and not light.sun.shadow_enabled, "also when the sun comes back")
	w.next()
	t.check(w.id == &"rain", "the next weather after sunny is rain")
	for id in [&"soft_shadows", &"volumetric_light"]: Components.set_on(id, true)
	game.queue_free()

func maps() -> void:
	var game = await open(&"coast")
	t.check(game.weather.id == &"sunset", "the Coast opens at sunset")
	game.load_map(&"test")
	t.check(game.weather.id == &"sunny", "the test track in the sun")
	game.weather.choose(&"rain", 0.0)
	game.load_map(&"coast")
	t.check(game.weather.id == &"rain" and same(game.weather.now, Weather.TABLE[&"rain"]) and not game.track.light.sun.visible, "a chosen weather goes along to another map")
	game.queue_free()

## Metres from 100 km/h to a standstill on the test track's straight.
func stop_from_100(game) -> float:
	var c: Car = game.car
	c.reset_to(game.track.spawn)
	for i in 30: await t.physics_frame
	c.linear_velocity = -c.global_basis.z * 100.0 / 3.6
	for w in c.wheels: w.omega = 100.0 / 3.6 / c.spec.wheel_radius
	c.throttle = 0.0
	c.brake = 1.0
	var from := c.global_position
	for i in 1200:
		await t.physics_frame
		if c.speed_mps < 0.3: break
	return from.distance_to(c.global_position)

func grip() -> void:
	var open_road := Vector3(0, 0, 500)
	var table := Surfaces.TABLE.duplicate(true)
	Surfaces.set_weather(0.0, 0.0, [])
	t.near(Surfaces.grip(&"tarmac", open_road).mu, 1.0, 0.001, "dry tarmac grips fully")
	Surfaces.set_weather(1.0, 0.0, [])
	t.near(Surfaces.grip(&"tarmac", open_road).mu, 0.70, 0.001, "wet tarmac grips at")
	t.check(Surfaces.under(&"tarmac", open_road) == &"wet" and Surfaces.under(&"grass", open_road) == &"grass", "tarmac counts as wet, grass stays grass")
	t.check(Surfaces.grip(&"grass", open_road).mu < 0.45, "wet grass is slippery (%.2f)" % Surfaces.grip(&"grass", open_road).mu)
	Surfaces.set_weather(0.5, 0.0, [])
	t.near(Surfaces.grip(&"tarmac", open_road).mu, 0.85, 0.001, "half wet lies in between")
	Surfaces.set_weather(0.0, 1.0, [])
	var dusty: float = Surfaces.grip(&"tarmac", open_road).mu
	t.check(dusty >= 0.85 and dusty <= 0.92 and Surfaces.under(&"tarmac", open_road) == &"dusty", "dust on the road takes a little grip (%.2f)" % dusty)
	t.check(Surfaces.TABLE == table, "the table itself never changes")
	var game = await open(&"coast")
	game.start(&"gt")
	game.controls.set_physics_process(false)
	game.weather.choose(&"rain", 0.0)
	for spot in [[(CoastLayout.TUNNEL.x + CoastLayout.TUNNEL.y) * 0.5, &"tarmac", "dry in the middle of the tunnel"], [CoastLayout.TUNNEL.x - 30.0, &"wet", "wet 30 m before it"], [CoastLayout.TUNNEL.y + 30.0, &"wet", "and 30 m after it"]]:
		game.car.reset_to(game.track.road_transform(spot[0]))
		for i in 5: await t.physics_frame
		t.check(game.car.wheels[0].surface == spot[1], "%s (%s)" % [spot[2], game.car.wheels[0].surface])
	game.queue_free()
	await t.process_frame
	game = await open(&"test")
	game.start(&"gt")
	game.controls.set_physics_process(false)
	game.weather.choose(&"sunny", 0.0)
	var dry: float = await stop_from_100(game)
	game.weather.choose(&"rain", 0.0)
	var wet: float = await stop_from_100(game)
	t.check(wet > dry * 1.2 and wet < dry * 1.6, "the GT stops from 100 km/h in %.1f m dry and %.1f m in the rain" % [dry, wet])
	t.check(TireModel.heated(90.0, 0.0, 0.0, 30.0, 1.0, 4.0) < TireModel.heated(90.0, 0.0, 0.0, 30.0, 1.0), "water cools the tyres")
	game.queue_free()

func roll(game, kmh: float) -> void:
	game.car.linear_velocity = -game.car.global_basis.z * kmh / 3.6
	for w in game.car.wheels: w.omega = kmh / 3.6 / game.car.spec.wheel_radius
	for i in 6: await t.physics_frame
	for i in 2: await t.process_frame

func air() -> void:
	var game = await open(&"coast")
	game.start(&"gt")
	game.controls.set_physics_process(false)
	var a: WeatherAir = game.weather.air
	var fx: CarEffects = game.car.find_children("*", "CarEffects", true, false)[0]
	t.check(not a.rain.visible and not a.splashes.visible and not a.grains.visible and not a.gusts.visible, "nothing flies at sunset")
	game.car.reset_to(game.track.road_transform(300.0))
	await roll(game, 100.0)
	t.check(not fx.spraying(), "a dry road gives no spray")
	game.weather.choose(&"rain", 0.0)
	for i in 3: await t.process_frame
	t.check(a.rain.visible and a.splashes.visible and not a.grains.visible and not a.gusts.visible, "rain: drops and splashes")
	Components.set_on(&"weather_effects", false)
	t.check(not a.rain.is_visible_in_tree() and not a.splashes.is_visible_in_tree(), "the F1 switch takes them away at once, even in a paused game")
	Components.set_on(&"weather_effects", true)
	t.check(a.rain.is_visible_in_tree(), "and brings them back")
	await roll(game, 100.0)
	t.check(fx.spraying(), "wheels throw spray at 100 km/h")
	await roll(game, 5.0)
	t.check(not fx.spraying(), "but not at walking pace")
	game.car.reset_to(game.track.road_transform((CoastLayout.TUNNEL.x + CoastLayout.TUNNEL.y) * 0.5))
	game.camera.snap()
	for i in 20: await t.process_frame
	t.check(not a.rain.visible and not a.splashes.visible, "no rain deep in the tunnel")
	game.car.reset_to(game.track.road_transform(300.0))
	game.camera.snap()
	game.weather.choose(&"dust", 0.0)
	for i in 20: await t.process_frame
	t.check(a.grains.visible and a.gusts.visible and not a.rain.visible, "dust: sand flies instead")
	Components.set_on(&"weather_effects", false)
	for i in 2: await t.process_frame
	t.check(not a.grains.visible and not a.gusts.visible, "the F1 switch takes it away")
	Components.set_on(&"weather_effects", true)
	game.load_map(&"test")
	game.load_car(&"gt")
	for i in 2: await t.process_frame
	t.check(a.grains.visible and game.find_children("*", "WeatherAir", true, false).size() == 1, "on another map there is still just one storm")
	game.queue_free()

func road() -> void:
	var game = await open(&"coast")
	var tarmac: ShaderMaterial = game.track.road._asphalt
	t.check(tarmac.next_pass == null, "a dry road costs nothing extra")
	game.weather.choose(&"rain", 0.0)
	t.check(tarmac.next_pass != null and tarmac.next_pass.get_shader_parameter("noise_tex") == tarmac.get_shader_parameter("noise_tex"), "a wet one mirrors what stands on it, with puddles in the same places")
	Components.set_on(&"wet_reflections", false)
	t.check(tarmac.next_pass == null, "the F1 switch takes the reflections away")
	game.weather.choose(&"sunny", 0.0)
	Components.set_on(&"wet_reflections", true)
	t.check(tarmac.next_pass == null, "switched on in the sun: still nothing to reflect")
	game.queue_free()

func screen() -> void:
	var game = await open(&"test")
	for id in CarSpec.IDS.filter(func(x): return not CarSpec.make(x).bike):
		game.start(id)
		game.controls.set_physics_process(false)
		game.weather.choose(&"sunny", 0.0)
		game.camera.mode = ChaseCamera.Mode.COCKPIT
		for i in 2: await t.process_frame
		var m: CarModel = game.model
		var s := m.windscreen()
		var eye: Vector3 = game.car.spec.eye + Vector3.UP * game.car.spec.cg_height
		t.check(s.base.z < eye.z - 0.3 and s.base.y < eye.y - 0.05 and s.top.y > eye.y and s.top.z > s.base.z and s.half > 0.5 and s.half < 0.95, "%s: the windscreen stands before the driver (%.2f m ahead, %.2f m high, %.2f m to each side)" % [id, eye.z - s.base.z, s.base.distance_to(s.top), s.half])
		t.check(not m.drops_shown(), "%s: dry glass in the sun" % id)
		game.weather.choose(&"rain", 0.0)
		for i in 2: await t.process_frame
		t.check(m.drops_shown() and m.wiping(), "%s: drops and wipers in the rain" % id)
		game.camera.mode = ChaseCamera.Mode.CHASE
		for i in 2: await t.process_frame
		t.check(not m.drops_shown(), "%s: not drawn from outside" % id)
	game.queue_free()

func sea() -> void:
	var tall := func(swell: float) -> float:
		var high := 0.0
		for i in 1500: high = maxf(high, Ocean.height(Vector2((i * 37) % 991, (i * 53) % 877) * 1.7, i * 0.11, swell))
		return high
	t.check(tall.call(Weather.TABLE[&"rain"].swell) > tall.call(Weather.TABLE[&"sunny"].swell) * 1.4, "the sea is rougher in the rain (%.2f m) than in the sun (%.2f m)" % [tall.call(Weather.TABLE[&"rain"].swell), tall.call(Weather.TABLE[&"sunny"].swell)])
	var steep := 0.0
	for i in 1500:
		var p := Vector2((i * 37) % 991, (i * 53) % 877) * 1.7
		steep = maxf(steep, absf(Ocean.height(p + Vector2(0.5, 0), i * 0.11, 1.35) - Ocean.height(p, i * 0.11, 1.35)) / 0.5)
	t.check(steep < 0.45, "but no wave steeper than water can stand (%.2f)" % steep)
	var game = await open(&"coast")
	game.weather.choose(&"rain", 0.0)
	t.near(game.track.ocean.swell, Weather.TABLE[&"rain"].swell, 0.001, "the map's sea gets the swell")
	t.check(Weather.TABLE[&"dust"].wind > Weather.TABLE[&"rain"].wind and Weather.TABLE[&"rain"].wind > Weather.TABLE[&"sunny"].wind, "wind: most in dust, then rain, least in the sun")
	game.queue_free()

func sound() -> void:
	var game = await open(&"coast")
	game.start(&"gt")
	game.controls.set_physics_process(false)
	var s: WeatherSound = game.weather.sound
	var hear := func(id: StringName, mode: int, at: float) -> Dictionary:
		game.weather.choose(id, 0.0)
		game.camera.mode = mode
		game.car.reset_to(game.track.road_transform(at))
		game.camera.snap()
		for i in 90: await t.process_frame
		return s.levels()
	var sunny: Dictionary = await hear.call(&"sunny", ChaseCamera.Mode.CHASE, 300.0)
	t.check(sunny.values().all(func(db): return db < -55.0), "silence in the sun")
	var rain: Dictionary = await hear.call(&"rain", ChaseCamera.Mode.CHASE, 300.0)
	t.check(rain.rain > -20.0 and rain.roof < -50.0, "rain all around, no drumming outside (%.0f, %.0f dB)" % [rain.rain, rain.roof])
	var inside: Dictionary = await hear.call(&"rain", ChaseCamera.Mode.COCKPIT, 300.0)
	t.check(inside.roof > -20.0 and inside.rain < rain.rain - 6.0, "in the cockpit it drums on the roof and is duller outside (%.0f, %.0f dB)" % [inside.roof, inside.rain])
	t.check(inside.wiper > -40.0, "and the wipers are heard")
	var tunnel: Dictionary = await hear.call(&"rain", ChaseCamera.Mode.COCKPIT, (CoastLayout.TUNNEL.x + CoastLayout.TUNNEL.y) * 0.5)
	t.check(tunnel.rain < -45.0 and tunnel.roof < -45.0, "quiet in the tunnel")
	var dust: Dictionary = await hear.call(&"dust", ChaseCamera.Mode.CHASE, 300.0)
	t.check(dust.storm > -20.0 and dust.rain < -55.0, "a storm wind in the dust")
	game.weather.choose(&"rain", 0.0)
	await roll(game, 100.0)
	for i in 30: await t.process_frame
	await roll(game, 100.0)
	var a = game.car.get_children().filter(func(c): return c is EngineAudio)[0]
	t.check(a._layers["roll_wet"].volume_db > a._layers["roll_tarmac"].volume_db and a._layers["roll_wet"].volume_db > -20.0, "wet tyres hiss (%.0f dB)" % a._layers["roll_wet"].volume_db)
	game.start(&"rally")
	game.start(&"gt")
	t.check(game.find_children("*", "WeatherSound", true, false).size() == 1, "changing cars leaves one set of sounds")
	game.queue_free()

func press(code: Key, echo := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	e.echo = echo
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func game() -> void:
	var game = await open(&"coast")
	press(KEY_T)
	t.check(game.weather.id == &"sunny" and game.hud.weather_id == &"sunny", "T in the garage goes from sunset to sunny")
	press(KEY_T, true)
	t.check(game.weather.id == &"sunny", "a held key does not race through them")
	var e := InputEventMouseButton.new()
	e.position = t.root.get_final_transform() * game.hud.weather_line().get_center()
	e.global_position = e.position
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	t.check(game.weather.id == &"rain" and game.map_id == &"coast" and game.hud.menu_open, "a click on the weather line goes on to rain")
	t.check(not game.hud.weather_line().intersects(Rect2(game.hud.size.x * 0.06, game.hud.size.y * 0.20 + 8, 520, 44)) and not game.hud.weather_line().intersects(game.hud.row(0)), "the line lies clear of the map and the cars")
	game.start(&"gt")
	press(KEY_T)
	t.check(game.weather.id == &"dust" and game.weather.busy(), "T while driving: the dust storm comes up slowly")
	t.check(game.hud.weather_note() == "Dust storm", "and its name shows")
	for i in 200: game.hud._process(0.02)
	t.check(game.hud.weather_note() == "", "for some seconds")
	press(KEY_T)
	t.check(game.weather.id == &"sunset", "after dust comes sunset again")
	t.check(Components.ids().has(&"weather_effects") and Components.ids().has(&"wet_reflections"), "F1 lists rain and dust, and reflections")
	t.check(game.hud.HELP.any(func(l): return l.contains("T: weather")), "the help line says so")
	game.queue_free()

func wash() -> void:
	var game = await open(&"coast")
	game.start(&"gt")
	game.controls.set_physics_process(false)
	var m: CarModel = game.model
	game.weather.choose(&"sunny", 0.0)
	var before: PackedByteArray = game.track.light.grade_shown()
	m.dirt = 0.8
	for i in 60: m.feel_weather(0.1)
	t.near(m.dirt, 0.8, 0.001, "dirt stays on in the sun")
	t.check(m.beam_strength() == 0.0, "no beams in clear air")
	game.weather.choose(&"rain", 0.0)
	t.check(game.track.light.grade_shown() != before, "the colours of an instant change are there at once, not some pictures later")
	for i in 600: m.feel_weather(0.1)
	t.check(m.dirt < 0.35 and m.dirt >= 0.03, "a minute of rain washes most of it off (%.2f left)" % m.dirt)
	t.check(m.beam_strength() > 0.0, "headlights light up the rain")
	game.car.reset_to(game.track.road_transform((CoastLayout.TUNNEL.x + CoastLayout.TUNNEL.y) * 0.5))
	m.dirt = 0.8
	for i in 60: m.feel_weather(0.1)
	t.near(m.dirt, 0.8, 0.001, "no washing in the tunnel")
	game.car.reset_to(game.track.road_transform(300.0))
	game.weather.choose(&"dust", 0.0)
	m.dirt = 0.03
	for i in 600: m.feel_weather(0.1)
	t.check(m.dirt > 0.12 and m.dirt < 0.6, "a minute standing in the dust leaves a coat (%.2f)" % m.dirt)
	t.check(m.beam_strength() > 0.0, "and lamps show in the dust")
	game.queue_free()

func sky() -> void:
	var game = await open(&"coast")
	game.set_process(false)
	var light: WorldLight = game.track.light
	for n in [game.weather, light]: n.set_process(false)
	game.weather.choose(&"rain", 0.0)
	t.near(light.cloud_material.get_shader_parameter("murk").w, Weather.TABLE[&"rain"].haze, 0.0001, "an instant change is in the sky at once")
	game.weather.choose(&"sunny", 2.0)
	var before := light.sky_draws
	for i in 180:
		game.weather._process(1.0 / 60.0)
		light._process(1.0 / 60.0)
	var n := light.sky_draws - before
	t.check(n >= 20 and n <= 48, "the sky and its reflections are drawn anew some 15 times a second while it changes, not in every picture (%d times in 3 s)" % n)
	t.near(light.cloud_material.get_shader_parameter("murk").w, Weather.TABLE[&"sunny"].haze, 0.0001, "the end of the change is not left out")
	t.near(light.cloud_material.get_shader_parameter("cover"), Weather.TABLE[&"sunny"].cloud_cover, 0.0001, "nor are its clouds")
	before = light.sky_draws
	for i in 60: light._process(1.0 / 60.0)
	t.check(light.sky_draws == before, "a steady sky is left alone")
	game.queue_free()
