extends RefCounted
## The motorbikes on a flat plane: figures, lean, wheelie, stoppie, falling off.
## Parts: speed, brake, lean, feel, tricks, fall, coast

var t
var c

func run(tree, args) -> void:
	t = tree
	c = load("res://tests/test_car.gd").new()
	c.t = t
	var id := StringName(args[0]) if args.size() > 0 else &"s1000rr"
	for part in (["speed", "brake", "lean", "feel", "tricks", "fall", "coast"] if args.size() < 2 else [args[1]]): await call(part, id)

func at_speed(id: StringName, kmh: float) -> Bike:
	var b: Bike = await c.spawn(id)
	b.linear_velocity = -b.global_basis.z * kmh / 3.6
	for w in b.wheels: w.omega = kmh / 3.6 / w.radius
	b.powertrain.gear = clampi(int(kmh / 50.0) + 1, 1, 6)
	b.powertrain.omega_e = kmh / 3.6 / b.spec.wheel_radius * b.powertrain.ratio(b.powertrain.gear)
	await c.tick()
	return b

## Holds the speed for a tick.
func hold(b: Bike, kmh: float) -> void:
	b.throttle = clampf((kmh / 3.6 - b.speed_mps) * 0.4 + 0.12, 0.0, 1.0)
	await c.tick()

func speed(id: StringName) -> void:
	var b: Bike = await c.spawn(id)
	t.check(b.wheels.size() == 2 and b.wheels[0].front and not b.wheels[1].front, "two wheels, one behind the other")
	t.check(b.linear_velocity.length() < 0.03, "stands still (%.4f m/s)" % b.linear_velocity.length())
	t.check(absf(b.lean) < 0.12 and b.lean < -0.04, "leans a little on the left foot (%.1f degrees)" % rad_to_deg(b.lean))
	t.near(b.wheels[0].load + b.wheels[1].load, b.spec.mass * 9.8, 0.03, "wheels carry bike and rider")
	b.throttle = 1.0
	var time := 0.0
	var t100 := 0.0
	var vmax := 0.0
	var up := 0.0
	while time < 45.0 and not b.crashed:
		await c.tick()
		time += 1.0 / 120.0
		if t100 == 0.0 and b.speed_mps >= 100 / 3.6: t100 = time
		vmax = maxf(vmax, b.speed_mps)
		up = maxf(up, b.pitch)
	t.check(not b.crashed, "full throttle from a standstill does not throw the rider off")
	t.near(t100, b.spec.zero_to_100, 0.10, "0-100 km/h seconds")
	t.near(vmax * 3.6, b.spec.top_speed_kmh, 0.06, "top speed km/h")
	t.check(up > 0.02 and up < 0.30, "the front wheel gets light and the control catches it (%.1f degrees)" % rad_to_deg(up))
	t.check(absf(b.global_position.x) < 30.0, "runs straight (%.1f m sideways)" % b.global_position.x)
	b.steer = 1.0
	b.throttle = 0.5
	for i in 480: await c.tick()
	t.check(not b.crashed, "full steering at top speed is survived (lean %.0f)" % rad_to_deg(b.lean))

func brake(id: StringName) -> void:
	var b := await at_speed(id, 103)
	b.brake = 1.0
	while b.speed_mps > 100 / 3.6: await c.tick()
	var from := b.global_position
	var low := 0.0
	for i in 1200:
		if b.speed_mps < 0.3 or b.crashed: break
		await c.tick()
		low = minf(low, b.pitch)
	var way := from.distance_to(b.global_position)
	t.check(not b.crashed and way > 34.0 and way < 46.0, "100-0 km/h in %.1f m (34 to 46)" % way)
	t.check(low < -0.01 and low > -0.35, "the bike dives (%.1f degrees)" % rad_to_deg(low))
	b.brake = 0.0
	for i in 240: await c.tick()
	t.check(b.linear_velocity.length() < 0.05 and b.global_basis.y.y > 0.99, "and then stands upright (%.2f m/s, up %.3f)" % [b.linear_velocity.length(), b.global_basis.y.y])
	b.brake = 1.0
	for i in 360: await c.tick()
	t.check(b.speed_mps < -0.4 and b.speed_mps > -1.8, "walks backwards (%.1f m/s)" % b.speed_mps)

func lean(id: StringName) -> void:
	# a steady bend: lean and sideways pull belong together
	var b := await at_speed(id, 80)
	b.steer = 0.5
	for i in 480: await hold(b, 80)
	var pull := absf(b.angular_velocity.dot(Vector3.UP)) * b.speed_mps / 9.8
	t.near(tan(b.lean / Bike.EXTRA), pull, 0.12, "lean fits the bend (%.0f degrees, %.2f g)" % [rad_to_deg(b.lean), pull])
	t.check(b.lean > 0.0 and b.angular_velocity.y < 0.0, "right is right")
	b.steer = 1.0
	var best := 0.0
	var recent := 0.0
	for i in 720:
		await hold(b, 80)
		recent = lerpf(recent, absf(b.angular_velocity.y) * b.speed_mps / 9.8, 0.02)
		if i > 240: best = maxf(best, recent)
	t.near(best, 1.12, 0.12, "cornering grip g")
	t.check(not b.crashed and rad_to_deg(b.lean) > 42.0 and rad_to_deg(b.lean) < 60.0, "knee-down lean (%.0f degrees)" % rad_to_deg(b.lean))
	# from side to side
	b.steer = -1.0
	var time := 0.0
	while b.lean > -0.7 and time < 3.0:
		await hold(b, 80)
		time += 1.0 / 120.0
	t.check(time > 0.35 and time < 1.3, "from side to side in %.2f s" % time)
	b.steer = 0.0
	for i in 240: await hold(b, 80)
	t.check(absf(b.lean) < 0.03 and absf(b.angular_velocity.y) < 0.03, "and up again without wobbling (%.2f degrees)" % rad_to_deg(b.lean))
	# a tight turn at walking pace
	b = await at_speed(id, 14)
	b.steer = -1.0
	var from := b.global_basis.z
	for i in 480: await hold(b, 14)
	t.check(not b.crashed and b.angular_velocity.y > 0.4, "turns round slowly too (%.2f rad/s)" % b.angular_velocity.y)
	for kmh in [40.0, 130.0, 200.0]:
		b = await at_speed(id, kmh)
		b.steer = 1.0
		var wobble := 0.0
		for i in 480:
			await hold(b, kmh)
			if i > 300: wobble = maxf(wobble, absf(b.angular_velocity.dot(-b.global_basis.z)))
		t.check(not b.crashed and wobble < 0.25, "full steering at %d km/h is steady (lean %.0f, wobble %.2f)" % [kmh, rad_to_deg(b.lean), wobble])
		b.brake = 1.0
		b.throttle = 0.0
		for i in 240: await c.tick()
		t.check(not b.crashed, "and braking in the bend too")

func feel(id: StringName) -> void:
	# tipping in: the bars go the other way first, and the bike does not fall over at once
	var b := await at_speed(id, 100)
	for i in 60: await hold(b, 100)
	b.steer = 0.8
	var bars := 0.0
	var early := 0.0
	var fastest := 0.0
	for i in 180:
		await hold(b, 100)
		if i < 40: bars = maxf(bars, -b.wheels[0].steer)
		if i == 5: early = b.lean
		fastest = maxf(fastest, b.angular_velocity.dot(-b.global_basis.z))
	t.check(bars > 0.004, "countersteering: bars %.2f degrees to the left for a bend to the right" % rad_to_deg(bars))
	t.check(b.lean > 0.5 and early < 0.08, "it tips in gently (%.1f degrees after 0.05 s) and leans to %.0f" % [rad_to_deg(early), rad_to_deg(b.lean)])
	t.check(fastest > 0.8 and fastest < 3.2, "rolls at up to %.1f rad/s" % fastest)
	# off the gas at speed the wind brakes, more when the rider sits up
	b = await at_speed(id, 220)
	b.throttle = 0.0
	b.powertrain.gear = 0
	b.tuck = 1.0
	for i in 5: await c.tick()
	var flat := b.speed_mps
	await c.tick()
	flat = (flat - b.speed_mps) * 120.0
	for i in 120: await c.tick()
	var up := b.speed_mps
	await c.tick()
	up = (up - b.speed_mps) * 120.0
	t.check(b.tuck < 0.4 and up > flat * 1.05, "sitting up brakes: %.2f m/s2 against %.2f lying flat" % [up, flat])
	# the front wheel lands after a wheelie: the bars shake and calm down
	b = await at_speed(id, 90)
	b._front_up = 0.6
	await c.tick()
	var most := 0.0
	var late := 0.0
	for i in 240:
		await hold(b, 90)
		if i < 40: most = maxf(most, absf(b.wheels[0].steer))
		if i > 200: late = maxf(late, absf(b.wheels[0].steer))
	t.check(most > 0.006 and late < 0.002 and not b.crashed, "the bars shake after a landing (%.1f degrees) and calm down (%.2f)" % [rad_to_deg(most), rad_to_deg(late)])
	# the same handful of gas in a bend, with the help and without
	for help in [true, false]:
		b = await at_speed(id, 70)
		b.tc_on = help
		b.esc_on = help
		b.powertrain.gear = 2
		b.steer = 1.0
		for i in 150: await hold(b, 70)
		var out := 0.0
		b.throttle = 1.0
		for i in 240:
			if b.crashed: break
			await c.tick()
			out = maxf(out, absf(b._aside))
		if help: t.check(not b.crashed and out < 0.16, "with the help, full gas in a bend holds (rear %.0f degrees out)" % rad_to_deg(out))
		else: t.check(out > 0.16, "without it the rear tyre slides (%.0f degrees out%s)" % [rad_to_deg(out), ", thrown off" if b.crashed else ", caught"])

func tricks(id: StringName) -> void:
	var b := await at_speed(id, 50)
	b.powertrain.gear = 1
	b.tc_on = false
	b.throttle = 1.0
	var top := 0.0
	for i in 480:
		if b.crashed: break
		await c.tick()
		top = maxf(top, b.pitch)
		b.throttle = 1.0 if b.pitch + b.pitch_rate * 0.3 < 0.6 else 0.0
	t.check(top > 0.30 and not b.crashed, "without the control a wheelie can be held (%.0f degrees)" % rad_to_deg(top))
	b.throttle = 0.0
	for i in 300: await c.tick()
	t.check(not b.crashed and b.wheels[0].contact and absf(b.pitch) < 0.06, "and set down again")
	b = await at_speed(id, 90)
	b.abs_on = false
	b.brake = 0.9
	var low := 0.0
	for i in 200:
		if b.crashed: break
		await c.tick()
		low = minf(low, b.pitch)
		b.brake = 0.0 if b.pitch < -0.2 else 0.9
	t.check(low < -0.10, "without ABS the rear wheel comes up (%.0f degrees)" % rad_to_deg(low))
	b = await c.spawn(id)
	b.throttle = 1.0
	b.brake = 1.0
	for i in 360: await c.tick()
	t.check(b.burnout and absf(b.speed_mps) < 1.5 and b.wheels[1].slip_speed > 5.0 and not b.crashed, "a burnout: the rear tyre spins at %.0f m/s" % b.wheels[1].slip_speed)

func fall(id: StringName) -> void:
	var b := await at_speed(id, 90)
	var seen := [0, 0]
	b.fell.connect(func(): seen[0] += 1)
	b.remounted.connect(func(): seen[1] += 1)
	var wall := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 6, 1)
	var s := CollisionShape3D.new()
	s.shape = box
	wall.add_child(s)
	c.root.add_child(wall)
	wall.global_position = b.global_position + Vector3(0, 2, -25)
	for i in 600: await c.tick()
	t.check(b.crashed and seen[0] == 1, "into a wall at 90 km/h: thrown off, once")
	t.check(b.global_position.is_finite() and b.linear_velocity.length() < 0.6 and absf(b.global_basis.y.y) < 0.6, "the bike comes to rest lying down (%.2f m/s, height %.2f, up %.2f)" % [b.linear_velocity.length(), b.global_position.y, b.global_basis.y.y])
	b.reset_to(Transform3D(Basis.IDENTITY, Vector3(50, 0, 0)))
	for i in 240: await c.tick()
	t.check(not b.crashed and seen[1] == 1 and b.global_basis.y.y > 0.99 and b.linear_velocity.length() < 0.05, "back on, upright")
	b = await c.spawn(id, 1.2)
	for i in 300: await c.tick()
	t.check(not b.crashed and b.global_basis.y.y > 0.99, "a drop of 1.2 m is survived")

## Round the real Coast road, quick but clean: eight riders share the lap, each does an eighth and a bit more.
func coast(id: StringName) -> void:
	var map := CoastMap.new()
	t.root.add_child(map)
	for i in 3: await t.physics_frame
	var full := map.length()
	var bikes: Array[Bike] = []
	var from: Array[float] = []
	for i in 8:
		var b := Bike.new()
		b.spec = CarSpec.make(id)
		t.root.add_child(b)
		b.collision_layer = 0
		b.add_to_group(&"cars")
		from.append(full * i / 8.0)
		b.reset_to(map.road_transform(from[i]) * Transform3D(Basis.IDENTITY, Vector3(2.0, 0.05, 0)))
		bikes.append(b)
	var share := full / 8.0 + 60.0
	var done := {}
	var fell := []
	var wide := 0.0
	var beside := {}
	var fastest := 0.0
	var steep := 0.0
	var worst := ""
	for tick in 120 * 60:
		for i in 8:
			var b := bikes[i]
			if done.has(i): continue
			var at: float = map.curve.get_closest_offset(b.global_position)
			var gone := fposmod(at - from[i], full)
			if gone > share and gone < full * 0.5: done[i] = tick / 120.0
			if b.crashed:
				fell.append("%.0f m at %.0f km/h" % [at, b._before.length() * 3.6])
				done[i] = -1.0
				continue
			var v := maxf(b.speed_mps, 1.0)
			# as fast as the tightest bend within braking distance allows
			var most := 70.0
			for k in 40:
				var s := 4.0 + k * 11.0
				var a: Vector3 = -map.road_transform(at + s).basis.z
				var c: Vector3 = -map.road_transform(at + s + 12.0).basis.z
				var turn := absf(Vector2(a.x, a.z).angle_to(Vector2(c.x, c.z))) / 12.0
				most = minf(most, sqrt(7.5 / maxf(turn, 0.0008) + 2.0 * 6.0 * s))
			var ahead := v * 0.8 + 5.0
			var to: Vector3 = b.to_local(map.road_transform(at + ahead) * Vector3(2.0, 0, 0))
			var side := b.global_basis.x.slide(b._road).normalized().dot(b.global_basis * to)
			b.steer = clampf(2.0 * v * v * side / (ahead * ahead) / maxf(b._reach(v), 0.5), -1.0, 1.0)
			b.throttle = clampf((most - v) * 0.4, 0.0, 1.0)
			b.brake = clampf((v - most) * 0.3 - 0.1, 0.0, 1.0)
			var off := absf((map.road_transform(at).affine_inverse() * b.global_position).x - 2.0)
			if off > wide:
				wide = off
				worst = "%.0f m along at %.0f km/h where %.0f is planned, lean %.0f" % [at, v * 3.6, most * 3.6, rad_to_deg(b.lean)]
			fastest = maxf(fastest, v)
			for w in b.wheels:
				if w.contact and w.surface != &"tarmac": beside["%.0f m at %.0f km/h" % [at, v * 3.6]] = true
			steep = maxf(steep, absf(b.lean))
		if done.size() == 8: break
		await t.physics_frame
	t.check(fell.is_empty(), "%s: nobody falls off on a quick lap of the Coast %s" % [id, ", ".join(fell)])
	t.check(done.size() == 8, "all eight parts of the lap are done")
	t.check(beside.is_empty() and wide < 4.0, "the wheels never leave the tarmac (%.1f m off the line, %s) %s" % [wide, worst, ", ".join(beside.keys().slice(0, 4))])
	t.check(fastest > 45.0 and steep > 0.5, "really riding: up to %.0f km/h, leaning %.0f degrees" % [fastest * 3.6, rad_to_deg(steep)])
	for b in bikes: b.queue_free()
	map.queue_free()
