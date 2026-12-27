extends RefCounted
## The graphics panel (F1): one switch per component, blur strength, quality.
func key(code: Key, echo := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	e.echo = echo
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func click(view: Transform2D, at: Vector2, button: MouseButton) -> void:
	var e := InputEventMouseButton.new()
	e.position = view * at
	e.global_position = e.position
	e.button_index = button
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func loaded(t, game) -> void:
	for i in 3: await t.process_frame
	while game.hud.loading: await t.process_frame

func run(t, _args) -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"coast"
	t.root.add_child(game)
	for i in 5: await t.process_frame
	game.start(&"supercar")
	t.check(not game.panel.visible, "closed at first")
	key(KEY_F1)
	for i in 2: await t.process_frame
	t.check(game.panel.visible and Input.mouse_mode != Input.MOUSE_MODE_HIDDEN, "F1 opens it and shows the mouse")
	t.check(game.panel.switches.keys() == Components.ids(), "one switch per component (%d)" % game.panel.switches.size())
	game.panel.switches[&"wave_shader"].button_pressed = false
	t.check(not Components.is_on(&"wave_shader") and not game.track.ocean.visible, "a click switches the component off")
	game.panel.blur.value = 0.25
	t.near(game.track.light.blur.strength, 0.25, 0.001, "blur strength")
	game.panel.quality.button_pressed = true
	t.near(t.root.scaling_3d_scale, 1.0, 0.001, "Ultra renders at full size")
	t.check(game.panel.switches.values().all(func(b): return b.focus_mode == Control.FOCUS_NONE), "driving keys never reach the switches")
	key(KEY_F1)
	await t.process_frame
	t.check(not game.panel.visible, "F1 closes it")
	key(KEY_F1)
	key(KEY_ESCAPE)
	await t.process_frame
	t.check(not game.panel.visible, "Esc closes the panel, not the game")
	var blur: MotionBlur = game.track.light.blur
	for how in ["next_camera", "reset_car", "look"]:
		blur.cut = false
		if how == "look": game.camera.look_back = true
		else: game.call(how)
		t.check(blur.cut, "no smear when the picture jumps (%s)" % how)
	game.camera.look_back = false
	for id in [&"particles", &"occlusion_culling", &"subsurface_scattering", &"light_baking"]: Components.set_on(id, false)
	game.open_menu()
	key(KEY_RIGHT)
	t.check(game.hud.loading and game.map_id == &"coast", "a loading notice shows before the map changes")
	key(KEY_RIGHT)
	key(KEY_ENTER)
	await loaded(t, game)
	t.check(game.map_id == &"test" and game.hud.menu_open, "keys pressed while loading do nothing")
	key(KEY_RIGHT, true)
	click(t.root.get_final_transform(), Vector2(game.hud.size.x * 0.06 + 20.0, game.hud.size.y * 0.20 + 20.0), MOUSE_BUTTON_WHEEL_UP)
	await loaded(t, game)
	t.check(game.map_id == &"test", "a held key or the mouse wheel does not change the map")
	game.start(&"supercar")
	key(KEY_F1)
	for i in 2: await t.process_frame
	t.check(game.panel.switches.keys() == Components.ids() and not game.panel.switches.has(&"wave_shader"), "another map lists its own components")
	t.near(game.track.light.blur.strength, 0.25, 0.001, "blur strength is kept on another map")
	t.near(t.root.scaling_3d_scale, 1.0, 0.001, "quality is kept on another map")
	key(KEY_F1)
	game.open_menu()
	click(t.root.get_final_transform(), Vector2(game.hud.size.x * 0.06 + 20.0, game.hud.size.y * 0.20 + 20.0), MOUSE_BUTTON_LEFT)
	await loaded(t, game)
	t.check(game.map_id == &"coast", "a click on the map line changes the map")
	t.check(not Components.is_on(&"wave_shader") and not game.track.ocean.visible, "what was off is still off, in the list and in the picture")
	var glow: Array = Scatter._made.values().filter(func(m): return m is ShaderMaterial).map(func(m): return m.get_shader_parameter("glow"))
	t.check(not CarEffects._shown and not t.root.use_occlusion_culling and glow.all(func(g): return g == 0.0), "also particles, culling and leaf glow")
	t.check((game.track.road._concrete + [game.track.road._asphalt]).all(func(m): return m.get_shader_parameter("baked") == 0.0), "and baked light, on walls and road alike")
	for id in Components.ids(): Components.set_on(id, true)
	GraphicsPreset.apply(&"high", t.root, game.track.light.env)
	game.queue_free()
