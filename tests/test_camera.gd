extends RefCounted
## The free camera that the mouse turns round the car, and the cinematic camera that cuts between shots.
var t
var game

func run(tree, _args) -> void:
	t = tree
	game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"coast"
	t.root.add_child(game)
	for i in 10: await t.physics_frame
	game.start(&"gt")
	game.controls.set_physics_process(false)
	await round_the_car()
	await cinematic()
	game.queue_free()

func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	game._unhandled_input(e)

func mouse(by: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = by
	e.screen_relative = by
	game._unhandled_input(e)

func wheel(button: MouseButton) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = true
	game._unhandled_input(e)

func frames(n: int) -> void:
	for i in n: await t.process_frame

## Where the camera is, seen from the car.
func spot() -> Vector3:
	return game.car.get_global_transform_interpolated().affine_inverse() * game.camera.global_position

func aims() -> float:
	return (-game.camera.global_basis.z).dot((game.car.get_global_transform_interpolated().origin - game.camera.global_position).normalized())

func round_the_car() -> void:
	game.car.reset_to(game.track.road_transform(300.0))
	game.camera.snap()
	await frames(60)
	var before := spot()
	mouse(Vector2(400, 0))
	await frames(30)
	t.check(spot().distance_to(before) < 0.3, "the mouse does nothing in the driving cameras")
	key(KEY_C)
	key(KEY_F)
	await frames(40)
	t.check(game.camera.mode == ChaseCamera.Mode.FREE and game.wanted_cursor() == Input.MOUSE_MODE_CAPTURED, "F starts the free camera and takes the mouse")
	# all the way round
	var seen := {}
	var worst := 1.0
	for i in 40:
		mouse(Vector2(60, 0))
		await frames(8)
		seen[posmod(roundi(atan2(spot().x, spot().z) / TAU * 8.0), 8)] = true
		worst = minf(worst, aims())
	t.check(seen.size() == 8 and worst > 0.97, "it goes all the way round and keeps looking at the car (%d of 8 sides, aim %.2f)" % [seen.size(), worst])
	mouse(Vector2(0, 5000))
	await frames(60)
	t.check(spot().y > 2.0 and spot().y > Vector2(spot().x, spot().z).length(), "up to a view from above (%s)" % spot())
	mouse(Vector2(0, -9000))
	await frames(60)
	var ground: float = game.camera.global_position.y - game.track.road_transform(300.0).origin.y
	t.check(ground > 0.1 and ground < 0.8, "and down to the road, not through it (%.2f m)" % ground)
	mouse(Vector2(0, 700))
	for i in 30: wheel(MOUSE_BUTTON_WHEEL_UP)
	var nearest := 99.0
	var half: Vector3 = game.car.spec.size * 0.5
	for i in 24:
		mouse(Vector2(100, 0))
		await frames(10)
		var s := spot() + Vector3(0, 0, game.car.spec.body_ahead)
		nearest = minf(nearest, maxf(maxf(absf(s.x) - half.x, absf(s.z) - half.z), s.y + game.car.spec.cg_height - half.y * 2.0))
	t.check(nearest > 0.15 and nearest < 1.2, "the wheel brings it close, never into the car (%.2f m)" % nearest)
	var close := spot().length()
	for i in 60: wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await frames(90)
	t.check(spot().length() > close + 5.0 and spot().length() < 20.0, "and far away again (%.1f m)" % spot().length())
	# it comes along while driving
	drive(28.0)
	var gap := spot().length()
	for i in 240:
		steer(28.0)
		await t.physics_frame
	await t.process_frame
	t.check(absf(spot().length() - gap) < 1.5 and aims() > 0.97, "it comes along at %d km/h" % roundi(game.car.speed_mps * 3.6))
	game.open_menu()
	t.check(game.wanted_cursor() == Input.MOUSE_MODE_VISIBLE, "the garage gives the cursor back")
	game.start(&"gt")
	key(KEY_F)
	await frames(2)
	t.check(game.camera.mode == ChaseCamera.Mode.HOOD and game.wanted_cursor() == Input.MOUSE_MODE_HIDDEN, "F again returns to the camera used before")
	key(KEY_K)
	key(KEY_F)
	key(KEY_C)
	t.check(game.camera.mode == ChaseCamera.Mode.HOOD, "C leaves the special cameras (%d)" % game.camera.mode)

func drive(speed: float) -> void:
	game.car.linear_velocity = -game.car.global_basis.z * speed
	for w in game.car.wheels: w.omega = speed / game.car.spec.wheel_radius

func steer(goal: float) -> void:
	var car: Car = game.car
	var d: float = game.track.curve.get_closest_offset(car.global_position)
	var aim: Vector3 = game.track.road_transform(d + 12.0 + car.speed_mps * 0.5).origin
	car.steer = clampf(car.global_basis.x.dot((aim - car.global_position).normalized()) * 5.0, -1.0, 1.0)
	car.throttle = clampf((goal - car.speed_mps) * 0.3, 0.0, 1.0)

func cinematic() -> void:
	game.car.reset_to(game.track.road_transform(300.0))
	drive(28.0)
	var cuts := [0]
	game.camera.jumped.connect(func(): cuts[0] += 1)
	key(KEY_K)
	t.check(game.camera.mode == ChaseCamera.Mode.CINEMATIC and game.hud.cinematic, "K starts the cinematic camera, the instruments make room")
	var kinds := {}
	var held := {}
	var total := 0
	var framed := 0
	var hidden := 0
	var under := 0
	var bent := 0.0
	var last := -1
	for i in 120 * 50:
		steer(28.0)
		await t.physics_frame
		if i % 4 != 0: continue
		total += 1
		var cam: ChaseCamera = game.camera
		var film = cam.film
		kinds[film.kind] = true
		if film.count != last: last = film.count
		held[last] = held.get(last, 0) + 1
		var at: Vector3 = game.car.get_global_transform_interpolated().origin
		if aims() > cos(deg_to_rad(cam.fov * 0.5)): framed += 1
		var ray := PhysicsRayQueryParameters3D.create(cam.global_position, at + Vector3.UP * 0.5, 1)
		if game.car.get_world_3d().direct_space_state.intersect_ray(ray): hidden += 1
		if cam.global_position.y < game.track.terrain.height(cam.global_position.x, cam.global_position.z) - 0.1 and game.track.tunnel_depth(at) < 0.0: under += 1
		bent = maxf(bent, absf(cam.doppler() - 1.0))
	t.check(kinds.size() >= 4 and held.size() >= 7 and held.size() <= 25, "50 seconds bring %d shots of %d kinds" % [held.size(), kinds.size()])
	t.check(cuts[0] >= held.size() - 1, "every cut is announced, so nothing smears (%d)" % cuts[0])
	t.check(framed > total * 0.97, "the car is in the picture %d%% of the time" % (framed * 100 / total))
	t.check(hidden < total * 0.05, "and hidden %d%% of the time" % (hidden * 100 / total))
	t.check(under == 0, "the camera is never under the ground (%d)" % under)
	t.check(bent > 0.03 and bent < 0.15, "passing the camera bends the engine note (%.0f%%)" % (bent * 100.0))
	# standing still
	game.car.throttle = 0.0
	game.car.brake = 1.0
	game.car.reset_to(game.track.road_transform(300.0))
	game.camera.snap()
	await frames(2)
	kinds.clear()
	for i in 120 * 20:
		await t.physics_frame
		kinds[game.camera.film.kind] = true
	t.check(kinds.size() >= 2 and not kinds.has(CinematicShots.Kind.ROADSIDE), "a parked car gets slow moving shots (%s)" % [kinds.keys()])
	key(KEY_K)
	await frames(2)
	t.check(game.camera.mode == ChaseCamera.Mode.HOOD and not game.hud.cinematic and game.camera.doppler() == 1.0, "K again returns to driving")
