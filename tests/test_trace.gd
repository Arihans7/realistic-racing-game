extends "res://tests/test_car.gd"
## Prints a time trace for tuning: trace <car> launch|slope|corner
func run(tree, args) -> void:
	t = tree
	var id := StringName(args[0])
	var mode: String = args[1]
	var car: Car = await spawn(id, 0.0, deg_to_rad(11.3) if mode == "slope" else 0.0)
	if mode == "slope": car.handbrake = 1.0
	if mode == "launch": car.throttle = 1.0
	if mode == "corner":
		car.throttle = 1.0
		while car.speed_mps < 80 / 3.6: await tick()
	for i in 120 * 9:
		if mode == "corner":
			car.steer = minf(1.0, i / 700.0)
			car.throttle = clampf((80 / 3.6 - car.speed_mps) * 0.5, 0.0, 0.7)
		await tick()
		var every := 30 if mode != "slope" else 12
		if i % every == 0 and (mode != "slope" or i > 200 and i < 420):
			var w := car.wheels
			print("t=%.2f v=%.3f km/h lat=%.2fg gear=%d rpm=%d cl=%.2f tc=%.2f steer=%.3f slip=%.2f %.2f %.2f %.2f load=%d %d %d %d wz=%.3f bs=%.3f" % [i / 120.0, car.speed_mps * 3.6, absf(car.angular_velocity.y) * car.speed_mps / 9.8, car.powertrain.gear, car.powertrain.rpm, car.powertrain.clutch, car._tc, w[0].steer, w[0].slip, w[1].slip, w[2].slip, w[3].slip, w[0].load, w[1].load, w[2].load, w[3].load, w[2].omega, car.body_slip])
	t.check(true, "trace")
