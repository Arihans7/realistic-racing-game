extends RefCounted
## A minute of scripted driving on the Coast: effects fire, the tunnel echoes, nothing piles up. `-- soak drive|effects`
var t
var game

func run(tree, args) -> void:
	t = tree
	var part: String = args[0] if args.size() > 0 else "all"
	game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"coast"
	t.root.add_child(game)
	for i in 10: await t.physics_frame
	game.start(&"supercar")
	game.controls.set_physics_process(false)
	if part in ["all", "effects"]: await effects()
	if part in ["all", "drive"]: await drive()
	game.queue_free()
	await t.process_frame

func steer(goal_kmh: float) -> void:
	var car: Car = game.car
	var track: Track = game.track
	var d := track.curve.get_closest_offset(car.global_position)
	var aim := track.road_transform(d + 12.0 + car.speed_mps * 0.5).origin
	car.steer = clampf(car.global_basis.x.dot((aim - car.global_position).normalized()) * 5.0, -1.0, 1.0)
	var off := goal_kmh / 3.6 - car.speed_mps
	car.throttle = clampf(off * 0.3, 0.0, 1.0)
	car.brake = clampf(-off * 0.15, 0.0, 1.0)

func effects() -> void:
	var car: Car = game.car
	# sorting thousands of plant groups for the paint's reflection cost 10 ms every eighth frame
	var small: Array = game.track.scatter.find_children("*", "GeometryInstance3D", true, false)
	t.check(small.size() > 1000 and small.all(func(n): return n.layers & game.model.reflects() == 0), "the car's reflection leaves out %d plant and rock groups" % small.size())
	var fx: CarEffects = car.find_children("*", "CarEffects", true, false)[0]
	var marks: SkidMarks = t.get_first_node_in_group(&"skid_marks")
	car.tc_on = false
	car.abs_on = false
	for i in 200:
		car.throttle = 1.0
		await t.physics_frame
	for i in 90:
		car.throttle = 0.0
		car.brake = 1.0
		await t.physics_frame
	t.check(marks.laid > 10, "hard braking leaves skid marks (%d pieces)" % marks.laid)
	car.brake = 0.0
	car.reset_to(game.track.road_transform(1300.0).translated_local(Vector3(-5.6, 0, 0)).rotated_local(Vector3.UP, 0.12))
	car.linear_velocity = -car.global_basis.z * 30.0
	for w in car.wheels: w.omega = 30.0 / car.spec.wheel_radius
	for i in 100: await t.physics_frame
	t.check(fx.sparks_lit > 0, "sliding along the guard rail throws sparks (%d bursts)" % fx.sparks_lit)
	Components.set_on(&"particles", false)
	var lit := fx.sparks_lit
	fx.sparks(car.global_position, Vector3.FORWARD)
	for i in 2: await t.process_frame     # the signal comes before the nodes run
	t.check(fx.sparks_lit == lit and not fx._smoke.any(func(p): return p.emitting), "the particles switch stops sparks and smoke")
	Components.set_on(&"particles", true)
	fx.flame()
	t.check(fx.flames_lit > 0, "the exhaust can flame")
	car.reset_to(game.track.road_transform(100.0))
	car.linear_velocity = -car.global_basis.z * 50.0
	for k in 3: await t.physics_frame
	fx.flame()
	var flame: Flash = fx._flames._used[-1]
	var behind := 0.0
	for k in 7:
		await t.process_frame
		flame._process(0.0)     # the signal comes before the nodes run
		var drawn := car.get_global_transform_interpolated()
		var pipe := drawn.affine_inverse() * flame.global_position
		var off := 9.0
		for x in car.spec.pipes(): off = minf(off, x.origin.distance_to(pipe))
		if flame.visible: behind = maxf(behind, off)
	t.check(behind < 0.05, "the flame stays at the pipe at 180 km/h (%.2f m away)" % behind)
	# sliding on the roof over sand
	car.reset_to(game.track.road_transform(250.0) * Transform3D(Basis(Vector3.BACK, PI), Vector3(-16.0, 1.2, 0)))
	car.linear_velocity = game.track.road_transform(250.0).basis * Vector3(0, 0, -18.0)
	var struck := fx.sparks_lit
	var slid := 0
	for k in 100:
		await t.physics_frame
		if car.scrape > 4.0: slid += 1
	t.check(slid > 5 and fx.sparks_lit == struck, "no sparks from sand (%d bursts in %d ticks of sliding)" % [fx.sparks_lit - struck, slid])
	# 24 pictures a second at 300 km/h: five physics ticks to a picture
	car.reset_to(game.track.road_transform(60.0))
	for k in 30: await t.physics_frame
	car.linear_velocity = -car.global_basis.z * 83.0
	fx.set_process(false)
	var had := marks.laid
	car.brake = 1.0
	for k in 30:
		await t.physics_frame
		if k % 5 == 0: fx._process(5.0 / 120.0)
	fx.set_process(true)
	car.brake = 0.0
	t.check(marks.laid - had > 25, "skid marks stay whole at 300 km/h and 24 fps (%d pieces, still %.0f m/s)" % [marks.laid - had, car.speed_mps])
	var i := AudioServer.get_bus_index(Ambience.bus())
	for spot in [[1300.0, false], [1720.0, true], [2100.0, false]]:
		car.reset_to(game.track.road_transform(spot[0]))
		game.camera.snap()
		for k in 20: await t.process_frame
		t.check(AudioServer.is_bus_effect_enabled(i, 0) == spot[1], "echo %s at %d m" % ["on" if spot[1] else "off", spot[0]])
		t.check(game.track.light.exposure_target == (1.7 if spot[1] else 1.0), "eyes used to %s at %d m" % ["the dark" if spot[1] else "daylight", spot[0]])
		t.check((game.track.light.sun.light_angular_distance == 0.0) == spot[1], "sun shadows %s at %d m" % ["hard, so no light leaks in" if spot[1] else "soft", spot[0]])
	# on the hill over the tunnel it is daylight
	var over: Transform3D = game.track.road_transform(1720.0)
	var down := PhysicsRayQueryParameters3D.create(over.origin + Vector3.UP * 80.0, over.origin + Vector3.UP * 8.0, 1)
	var top: Vector3 = car.get_world_3d().direct_space_state.intersect_ray(down).position
	car.reset_to(Transform3D(over.basis, top))
	game.camera.snap()
	for k in 20: await t.process_frame
	t.check(not AudioServer.is_bus_effect_enabled(i, 0) and game.track.light.exposure_target == 1.0 and game.track.light.sun.light_angular_distance > 0.0, "no echo and no dark-adapted eyes on the hill %.0f m above it" % (top.y - over.origin.y))

func drive() -> void:
	Components.set_on(&"traffic", false)      # this driver does not look out for others; `traffic life` watches them for a minute
	for i in 600:
		steer(110.0)
		await t.physics_frame
	var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var memory := Performance.get_monitor(Performance.MEMORY_STATIC)
	var from: float = game.track.curve.get_closest_offset(game.car.global_position)
	for i in 7200:
		steer(110.0 if i % 1200 < 900 else 60.0)
		await t.physics_frame
	var went := fposmod(game.track.curve.get_closest_offset(game.car.global_position) - from, game.track.length())
	t.check(went > 1000.0, "a minute of driving round the lap (%.0f m)" % went)
	t.check(Performance.get_monitor(Performance.OBJECT_NODE_COUNT) == nodes, "no node was added (%d before, %d after)" % [nodes, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	var grew := (Performance.get_monitor(Performance.MEMORY_STATIC) - memory) / 1048576.0
	t.check(grew < 5.0, "memory grew %.2f MB, less than 5" % grew)
