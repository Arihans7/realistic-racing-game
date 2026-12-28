extends RefCounted
## The motorbike models and their rider: everything moves with the ride. `-- bike_model <id>`
var t
var game
var b: Bike
var m: BikeModel
var r: Rider

func wait(n: int) -> void:
	for i in n: await t.physics_frame
	await t.process_frame

func hold(kmh: float, steer: float, n: int) -> void:
	for i in n:
		b.steer = steer
		b.throttle = clampf((kmh / 3.6 - b.speed_mps) * 0.4 + 0.12, 0.0, 1.0)
		await t.physics_frame
	await t.process_frame

## Farthest a hand is from its grip and a boot's sole from its peg, metres.
func hands_off() -> float:
	var most := 0.0
	for tag in ["L", "R"]: most = maxf(most, r._moved("Hand_" + tag, "Grip_" + tag).distance_to(m.grip(tag)[0]))
	return most

func feet_off(tags: Array) -> float:
	var most := 0.0
	for tag in tags:
		var ball: Vector3 = r._now["Foot_" + tag] * (r._rest["Foot_" + tag].affine_inverse() * ((r.joints["Toe_" + tag] as Vector3).lerp(r.joints["Ankle_" + tag], 0.18) + Vector3(0, -0.036, 0)))
		most = maxf(most, ball.distance_to(m.spot("Peg_" + tag)))
	return most

func at_speed(kmh: float) -> void:
	b.reset_to(game.track.spawn)
	await t.physics_frame
	b.linear_velocity = -b.global_basis.z * kmh / 3.6
	for w in b.wheels: w.omega = kmh / 3.6 / w.radius
	b.powertrain.gear = clampi(int(kmh / 50.0) + 1, 1, 6)

func run(tree, args) -> void:
	t = tree
	var id := StringName(args[0]) if args.size() > 0 else &"s1000rr"
	game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"test"
	t.root.add_child(game)
	await wait(10)
	game.start(id)
	game.controls.set_physics_process(false)
	b = game.car
	t.check(b is Bike, "%s is a motorbike" % id)
	if not CarModel.has(id):
		t.check(b.find_children("*", "MeshInstance3D", true, false).size() > 10, "without its model it has a stand-in body")
		game.queue_free()
		return
	m = game.model
	r = m.rider
	await wait(200)
	for n in ["Body", "Fork", "ForkLow", "Swing", "Wheel_F", "Wheel_R", "Glass", "Dials", "Seat", "Peg_L", "Peg_R", "Axis"]:
		if m.part(n) == null: t.check(false, "has a part %s" % n)
	t.near(m.hub(0).distance_to(m.hub(1)), b.spec.wheelbase, 0.02, "wheelbase of the model")
	for i in 2: t.near(m.radius(i), b.wheels[i].radius, 0.05, "wheel size %d" % i)
	t.near(m.hub(0).y + b.spec.cg_height, m.radius(0), 0.02, "the front wheel stands on the road")
	# standing
	t.check(hands_off() < 0.02, "standing: hands on the grips (%.1f cm)" % (hands_off() * 100.0))
	var sole: Vector3 = r.global_transform * r._moved("Foot_L", "Toe_L")
	t.check(sole.y < 0.09 and sole.y > 0.0 and feet_off(["R"]) < 0.03, "left foot on the ground, right one on its peg (toe at %.2f m)" % sole.y)
	t.check(r._bones.find_children("Helmet*", "", true, false).size() == 1 and r._now.Head.basis.y.y > 0.95, "helmet on, head up")
	var upright: float = r._now.Chest.basis.y.dot(Vector3.UP)
	# fast
	await at_speed(200)
	for i in 160:
		b.throttle = 1.0
		await t.physics_frame
	await t.process_frame
	t.check(r.tuck > 0.8 and r._now.Chest.basis.y.dot(Vector3.UP) < upright - 0.25, "tucks in at speed")
	t.check(hands_off() < 0.02 and feet_off(["L", "R"]) < 0.03, "hands and feet stay in place (%.1f, %.1f cm)" % [hands_off() * 100.0, feet_off(["L", "R"]) * 100.0])
	var before := m._wheels[0].position
	for i in 50:
		b.throttle = 0.0
		b.brake = 1.0
		await t.physics_frame
	await t.process_frame
	t.check(m._wheels[0].position.y > before.y + 0.01 and m.brake_glow() > 5.0, "braking: the fork dives (%.0f mm), the brake light is on" % ((m._wheels[0].position.y - before.y) * 1000.0))
	t.check(m.heat[0] > 60.0, "and the discs get warm (%.0f degrees)" % m.heat[0])
	b.brake = 0.0
	# bends, both ways
	for way in [1.0, -1.0]:
		await at_speed(70)
		await hold(70, way, 150)
		var hips: float = r._now.Hips.origin.x * way
		var tag := "R" if way > 0 else "L"
		var knee: float = r._now["Shin_" + tag].origin.x * way
		t.check(b.lean * way > 0.7 and hips > 0.08 and knee > 0.30, "%s bend: hangs off (%.2f m), knee out (%.2f m)" % ["right" if way > 0 else "left", hips, knee])
		var level: float = absf((b.global_basis * r._now.Head.basis.y).angle_to(Vector3.UP))
		t.check(level < absf(b.lean) * 0.75, "the head stays more upright than the bike (%d against %d degrees)" % [rad_to_deg(level), rad_to_deg(absf(b.lean))])
		t.check(hands_off() < 0.02 and feet_off(["L", "R"]) < 0.03, "hands and feet stay in place (%.1f, %.1f cm)" % [hands_off() * 100.0, feet_off(["L", "R"]) * 100.0])
		# the tyre touches the road beside its middle and does not sink in
		var low := 9.0
		var tyre: MeshInstance3D = m._wheels[1]
		for v in tyre.mesh.get_faces(): low = minf(low, (tyre.global_transform * v).y)
		t.check(low > -0.035 and low < 0.02, "the rear tyre rolls on its edge (%.0f mm)" % (low * 1000.0))
	# steering while creeping
	await at_speed(8)
	await hold(8, 1.0, 60)
	t.check((m._fork.basis * Vector3.FORWARD).x > 0.1, "the bars turn right with the wheel")
	# helmet view
	game.camera.mode = ChaseCamera.Mode.COCKPIT
	await wait(5)
	t.check(game.camera.global_position.distance_to(r.global_transform * r.eye()) < 0.12, "helmet view from the rider's eyes")
	t.check(r._head_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and m.dials_on(), "the helmet itself is not in the way, the screen is live")
	game.weather.choose(&"rain", 0.0)
	await wait(3)
	t.check(m.drops_shown(), "drops on the visor in the rain")
	game.camera.mode = ChaseCamera.Mode.CHASE
	await wait(3)
	t.check(not m.drops_shown(), "not seen from outside")
	game.weather.choose(&"sunny", 0.0)
	# colours
	game.next_paint()
	t.check(r._suit.get_shader_parameter(&"color") == m.paint() and r._helmet.get_shader_parameter(&"color") == m.paint(), "P changes leathers and helmet to %s" % CarModel.PAINTS[m.paint_index][0])
	m.dirt = 0.5
	await wait(3)
	t.check(m.part("Body").material_overlay != null, "gets dirty")
	m.dirt = 0.02
	await wait(3)
	t.check(m.part("Body").material_overlay == null, "and clean again")
	# falling off
	await at_speed(80)
	await hold(80, 0.0, 20)
	b.fall()
	await wait(3)
	t.check(r.bodies.size() == Rider.FLESH.size(), "thrown off: %d loose limbs" % r.bodies.size())
	await wait(700)
	var hips_at: Vector3 = r.bodies.Hips.global_position
	var spread := 0.0
	for x in r.bodies.values(): spread = maxf(spread, x.global_position.distance_to(hips_at))
	t.check(spread < 1.3 and hips_at.y > -0.05 and hips_at.y < 0.5 and r.bodies.Hips.linear_velocity.length() < 0.5, "lies on the ground in one piece (%.2f m across, hips at %.2f m)" % [spread, hips_at.y])
	t.check(hips_at.distance_to(b.global_position) > 0.7, "beside the bike (%.1f m)" % hips_at.distance_to(b.global_position))
	game.reset_car()
	await wait(240)
	t.check(r.bodies.is_empty() and not b.crashed and hands_off() < 0.02, "R: back on the bike")
	b.fall()
	await wait(5)
	game.start(&"gt")
	await wait(5)
	t.check(game.get_children().filter(func(c): return c is RigidBody3D and not c is Car).is_empty(), "changing the vehicle leaves nobody lying about")
	game.queue_free()
