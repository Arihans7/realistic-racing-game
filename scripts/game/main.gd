extends Node3D
## Stage 1 flow: garage menu over the proving ground, then drive.

const MAPS: Array[StringName] = [&"coast", &"test"]
var map_id: StringName = &"coast"
var track: Track
var car: Car
var weather := Weather.new()
var camera := ChaseCamera.new()
var controls := PlayerInput.new()
var hud := Hud.new()
var panel := GraphicsPanel.new(self)
var model: CarModel
var paint_index := -1      # -1: nothing chosen yet, every car wears its own first colour
var _stuck := 0.0
var _drove_with := ChaseCamera.Mode.CHASE     # the camera to go back to from the free and the cinematic one

func _ready() -> void:
	weather.changed.connect(func(id): hud.weather_id = id)
	add_child(weather)
	load_map(map_id)
	add_child(controls)
	add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	layer.add_child(panel)
	hud.picked.connect(start)
	hud.map_changed.connect(change_map)
	hud.weather_changed.connect(weather.next)
	camera.jumped.connect(func(): track.light.blur.cut = true)
	load_car(&"supercar")
	open_menu()

func load_map(id: StringName) -> void:
	map_id = id
	if track:
		remove_child(track)
		track.queue_free()
		Components.clear()
	track = CoastMap.new() if id == &"coast" else TestTrack.new()
	add_child(track)
	weather.attach(track)
	var marks := SkidMarks.new()
	track.add_child(marks)
	Ambience.set_echo(0.0)
	Components.register(&"object_pooling", func(on): marks.visible = on)
	Components.register(&"particles", CarEffects.show_all)
	camera.track = track
	if panel.is_inside_tree(): panel.apply()
	else: GraphicsPreset.apply(&"high", get_viewport(), track.light.env)
	hud.map_id = id

func change_map(step: int) -> void:
	if hud.loading: return
	hud.loading = true
	for i in 2: await get_tree().process_frame     # until the notice is on the screen
	load_map(MAPS[posmod(MAPS.find(map_id) + step, MAPS.size())])
	load_car(car.spec.id)
	await get_tree().process_frame     # keys pressed meanwhile arrive now and are ignored
	hud.loading = false

func load_car(id: StringName) -> void:
	if car:
		car.queue_free()
		remove_child(car)
	var spec := CarSpec.make(id)
	car = Bike.new() if spec.bike else Car.new()
	car.spec = spec
	add_child(car)
	car.add_to_group(&"cars")
	var detailed := CarModel.has(id)
	if detailed:
		model = BikeModel.new() if spec.bike else CarModel.new()
		model.paint_index = paint_index
		car.add_child(model)
	else:
		model = null
		car.add_child(CarVisual.new())
	if not detailed and camera.mode == ChaseCamera.Mode.COCKPIT: camera.mode = ChaseCamera.Mode.CHASE
	if not detailed and _drove_with == ChaseCamera.Mode.COCKPIT: _drove_with = ChaseCamera.Mode.CHASE
	var sound := EngineAudio.new()
	car.add_child(sound)
	var effects := CarEffects.new()
	car.add_child(effects)
	sound.popped.connect(effects.flame)
	for n in car.find_children("*", "VisualInstance3D", true, false): n.layers = 2 if detailed else 3   # 2: lit by lamps meant for cars; detailed cars must not show up in their own reflections
	car.reset_to(track.spawn)
	controls.car = car
	hud.car = car
	weather.car = car
	if track.traffic: track.traffic.player = car
	camera.car = car
	camera.snap()
	camera.make_current()

func next_paint() -> void:
	paint_index = ((model.paint_index if model else paint_index) + 1) % CarModel.PAINTS.size()
	if model: model.set_paint(paint_index)

## Chase, bonnet, cockpit; from the free or the cinematic camera, back to the one used before.
func next_camera() -> void:
	if camera.mode >= ChaseCamera.Mode.FREE: special_camera(camera.mode)
	else: camera.next_mode()

## The free or the cinematic camera on, or off again.
func special_camera(mode: ChaseCamera.Mode) -> void:
	if camera.mode < ChaseCamera.Mode.FREE: _drove_with = camera.mode
	camera.mode = _drove_with if camera.mode == mode else mode
	camera.snap()
	hud.cinematic = camera.mode == ChaseCamera.Mode.CINEMATIC
	show_cursor()

## The free camera holds the mouse, so that it can turn without end; menus need the pointer.
func wanted_cursor() -> Input.MouseMode:
	if hud.menu_open or panel.visible: return Input.MOUSE_MODE_VISIBLE
	return Input.MOUSE_MODE_CAPTURED if camera.mode == ChaseCamera.Mode.FREE else Input.MOUSE_MODE_HIDDEN

func show_cursor() -> void:
	Input.mouse_mode = wanted_cursor()

func start(id: StringName) -> void:
	load_car(id)
	hud.menu_open = false
	controls.enabled = true
	show_cursor()

func close_panel() -> void:
	panel.visible = false
	show_cursor()

func open_menu() -> void:
	panel.visible = false
	hud.menu_open = true
	controls.enabled = false
	show_cursor()

## Back on the road at the nearest point, upright and facing along the lap.
func reset_car() -> void:
	car.reset_to(track.recover(car.global_position))
	if track.traffic: track.traffic.make_room()
	camera.snap()

func _physics_process(_dt: float) -> void:
	if car and track.is_lost(car.global_position):
		reset_car()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and car and is_inside_tree():
		controls.release()
		controls.enabled = false
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and is_inside_tree():
		controls.enabled = not hud.menu_open
		show_cursor()

func _unhandled_input(e: InputEvent) -> void:
	if camera.mode == ChaseCamera.Mode.FREE and not hud.menu_open and not panel.visible:
		if e is InputEventMouseMotion: camera.orbit(e.screen_relative)
		elif e is InputEventMouseButton and e.pressed:
			if e.button_index == MOUSE_BUTTON_WHEEL_UP: camera.zoom(-1.0)
			elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: camera.zoom(1.0)
	if e is InputEventJoypadButton and e.pressed and not hud.menu_open:
		match e.button_index:
			JOY_BUTTON_Y: next_camera()
			JOY_BUTTON_X: next_paint()
			JOY_BUTTON_DPAD_UP: special_camera(ChaseCamera.Mode.FREE)
			JOY_BUTTON_DPAD_DOWN: special_camera(ChaseCamera.Mode.CINEMATIC)
			JOY_BUTTON_DPAD_RIGHT: weather.next()
			JOY_BUTTON_BACK: reset_car()
			JOY_BUTTON_START: open_menu()
	if not e is InputEventKey or e.echo:
		return
	if e.physical_keycode == KEY_V:
		camera.look_back = e.pressed
	if not e.pressed:
		return
	if e.physical_keycode == KEY_ESCAPE:
		if panel.visible: close_panel()
		else: get_tree().quit()
	if e.physical_keycode == KEY_P: next_paint()
	if e.physical_keycode == KEY_T: weather.next()
	if hud.menu_open:
		return
	match e.physical_keycode:
		KEY_F1:
			if panel.visible: close_panel()
			else:
				panel.toggle()
				show_cursor()
		KEY_C: next_camera()
		KEY_F: special_camera(ChaseCamera.Mode.FREE)
		KEY_K: special_camera(ChaseCamera.Mode.CINEMATIC)
		KEY_R: reset_car()
		KEY_TAB: open_menu()
		KEY_1: car.abs_on = not car.abs_on
		KEY_2: car.tc_on = not car.tc_on
		KEY_3: car.esc_on = not car.esc_on
		KEY_L:
			if car.spec.low_range > 1.0 and absf(car.speed_mps) < 3.0: car.powertrain.use_low_range = not car.powertrain.use_low_range
