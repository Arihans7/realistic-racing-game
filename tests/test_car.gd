extends RefCounted
## Drives a real Car on a flat plane and compares it with the published figures.

var root: Node3D
var t

func tick(n := 1) -> void:
	for i in n: await t.physics_frame

func spawn(id: StringName, y := 0.0, tilt := 0.0, parked := false) -> Car:
	if root: root.queue_free()
	root = Node3D.new()
	t.root.add_child(root)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()   # Jolt's boundary plane is only 2 km wide, too short for top speed
	box.size = Vector3(20000, 10, 20000)
	shape.shape = box
	shape.position.y = -5.0
	ground.add_child(shape)
	ground.rotation.x = tilt
	ground.set_meta(&"surface", &"tarmac")
	root.add_child(ground)
	var car: Car = Bike.new() if CarSpec.make(id).bike else Car.new()
	car.spec = CarSpec.make(id)
	root.add_child(car)
	car.reset_to(Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(0, y, 0)))
	car.handbrake = 1.0 if parked else 0.0
	await tick(150)
	return car

func run(tree, args) -> void:
	t = tree
	var id := StringName(args[0]) if args.size() > 0 else &"supercar"
	var spec := CarSpec.make(id)
	var part: String = args[1] if args.size() > 1 else "all"
	if part != "handling": await speed(id, spec)
	if part != "speed": await handling(id, spec)

func speed(id: StringName, spec: CarSpec) -> void:
	# rest
	var car: Car = await spawn(id)
	t.check(car.linear_velocity.length() < 0.02, "sits still (%.4f m/s)" % car.linear_velocity.length())
	t.near(car.global_position.y, spec.cg_height, 0.06, "rides at its design height")
	var total := 0.0
	for w in car.wheels: total += w.load
	t.near(total, spec.mass * 9.8, 0.02, "wheels carry the car's weight")

	# 0-100 and top speed
	car.throttle = 1.0
	var time := 0.0
	var t100 := 0.0
	var vmax := 0.0
	while time < 75.0:
		await tick()
		time += 1.0 / 120.0
		if t100 == 0.0 and car.speed_mps >= 100 / 3.6: t100 = time
		vmax = maxf(vmax, car.speed_mps)
	t.near(t100, spec.zero_to_100, 0.10, "0-100 km/h seconds")
	t.near(vmax * 3.6, spec.top_speed_kmh, 0.10, "top speed km/h")
	t.check(absf(car.global_position.x) < 25.0, "runs straight (%.1f m sideways)" % car.global_position.x)

	# full lock at top speed
	car.steer = 1.0
	car.throttle = 0.5
	var up := 1.0
	for i in 120 * 5:
		await tick()
		up = minf(up, car.global_basis.y.y)
	t.check(up > 0.8, "full lock at top speed does not flip it (lean %.2f)" % up)

func handling(id: StringName, spec: CarSpec) -> void:
	# braking
	var car: Car = await spawn(id)
	car.throttle = 1.0
	while car.speed_mps < 102 / 3.6: await tick()
	car.throttle = 0.0
	car.brake = 1.0
	while car.speed_mps > 100 / 3.6: await tick()
	var from := car.global_position
	while car.speed_mps > 0.3: await tick()
	var dist := from.distance_to(car.global_position)
	t.check(dist > 28.0 and dist < 45.0, "100-0 km/h in %.1f m (31-45, 10%% tolerance)" % dist)

	# cornering: hold about 80 km/h and wind on steering
	car = await spawn(id)
	car.throttle = 1.0
	while car.speed_mps < 80 / 3.6: await tick()
	var best := 0.0
	var recent := 0.0
	for i in 120 * 9:
		car.steer = minf(1.0, i / 700.0)
		car.throttle = clampf((80 / 3.6 - car.speed_mps) * 0.5, 0.0, 0.7)
		await tick()
		recent = lerpf(recent, absf(car.angular_velocity.y) * car.speed_mps / 9.8, 0.02)
		if i > 200: best = maxf(best, recent)
	var wanted: float = {&"supercar": 1.01, &"gt": 1.02, &"rally": 1.0, &"offroad": 0.75}[id]
	t.near(best, wanted, 0.10, "cornering grip g")

	# standing on a slope with the handbrake
	car = await spawn(id, 0.0, deg_to_rad(11.3), true)
	await tick(240)
	from = car.global_position
	var shake := 0.0
	for i in 480:
		await tick()
		shake = maxf(shake, car.linear_velocity.length())
	t.check(from.distance_to(car.global_position) < 0.02 and shake < 0.03, "handbrake holds a 20%% slope (moved %.3f m, %.3f m/s)" % [from.distance_to(car.global_position), shake])

	# 6 m drop
	car = await spawn(id, 6.0)
	await tick(600)
	t.check(car.global_position.is_finite() and car.linear_velocity.length() < 0.1 and car.global_basis.y.y > 0.95, "survives a 6 m drop upright and at rest")
