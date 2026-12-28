extends SceneTree
## Photographs the traffic. godot --path . --resolution 1280x720 --windowed -s tests/traffic_shots.gd -- <folder> <weathers> <views>
## Lists are joined with commas. Views: follow, meet, bus, tunnel, far, side, crash.
var game
var dir := ""
## where the player drives, km/h, and who else is there: type, metres ahead, direction, m/s
const VIEWS := {
	"follow": [300.0, 60.0, [["civic", 13.0, 1, 16.6], ["fuso", 34.0, 1, 16.6], ["prado", 26.0, -1, 18.0], ["crown", 70.0, -1, 18.0]]],
	"meet": [2300.0, 60.0, [["prado", 19.0, -1, 20.0], ["victoria", 38.0, -1, 20.0], ["van", 24.0, 1, 16.6]]],
	"bus": [1000.0, 50.0, [["bus", 20.0, 1, 13.8], ["crown", 16.0, -1, 20.0], ["civic", 60.0, -1, 20.0]]],
	"tunnel": [1640.0, 60.0, [["victoria", 13.0, 1, 16.6], ["civic", 30.0, -1, 18.0], ["fuso", 60.0, -1, 18.0]]],
	"far": [400.0, 80.0, [["civic", 70.0, 1, 22.0], ["bus", 120.0, -1, 17.0], ["prado", 180.0, 1, 22.0], ["crown", 240.0, -1, 20.0]]],
	"side": [3300.0, 60.0, [["crown", 3.0, -1, 0.0], ["van", 14.0, 1, 16.6], ["victoria", -13.0, 1, 16.6]]],
	"crash": [2200.0, 90.0, [["civic", 24.0, 1, 4.0], ["prado", 60.0, -1, 14.0]]],
}

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	dir = a[0]
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 30: await process_frame
	game.start(&"gt")
	game.controls.set_physics_process(false)
	for id in a[1].split(","):
		game.weather.choose(StringName(id), 0.0)
		for i in 20: await process_frame
		for v in a[2].split(","): await shoot(v, id)
	quit()

func shoot(view: String, weather: String) -> void:
	var spec: Array = VIEWS[view]
	var car: Car = game.car
	var traffic: Traffic = game.track.traffic
	var secs := 0.9 if view != "crash" else 2.4
	var back: float = spec[1] / 3.6 * secs
	var start: float = spec[0] - back
	car.reset_to(game.track.road_transform(start).translated_local(Vector3(3.0, 0, 0)))
	car.linear_velocity = -car.global_basis.z * spec[1] / 3.6
	for w in car.wheels: w.omega = spec[1] / 3.6 / car.spec.wheel_radius
	car.powertrain.gear = 3
	traffic.make_room()
	for c in traffic.cars: c.set_road(false)
	for who in spec[2]:
		var c: TrafficCar = traffic.cars.filter(func(k): return k.type == StringName(who[0]) and not k.on_road)[0]
		var gone: float = back if view != "crash" else 0.0
		c.place(game.track, fposmod(spec[0] + who[1] - who[2] * who[3] * secs * (1.0 if view != "crash" else 0.0) - (back if view == "crash" else 0.0), game.track.length()), who[2])
		c.driver.v = who[3]
		c.driver.wish = maxf(who[3], 0.01)
	game.camera.mode = ChaseCamera.Mode.FREE if view in ["side", "crash"] else ChaseCamera.Mode.CHASE
	game.camera._turn = Vector2(2.2, 0.10) if view == "side" else Vector2(0.7, 0.16)
	game.camera._turn_now = game.camera._turn
	game.camera.snap()
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < secs * 1000.0:
		var d: float = game.track.curve.get_closest_offset(car.global_position)
		var aim: Vector3 = game.track.road_transform(d + 12.0) * Vector3(3.0, 0, 0)
		car.steer = clampf(car.global_basis.x.dot((aim - car.global_position).normalized()) * 5.0, -1.0, 1.0)
		car.throttle = 0.35 if car.speed_mps * 3.6 < spec[1] and view != "crash" else 0.0
		await physics_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(dir + "/t_%s_%s.jpg" % [view, weather], 0.92)
