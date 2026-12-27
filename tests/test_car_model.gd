extends RefCounted
## A detailed car: parts, fit with the physics car, lights, brake heat, dirt, paint, cockpit. `-- car_model supercar|gt|rally|offroad`
const NODES := ["Body", "Glass", "Interior", "SteeringWheel", "Dials", "Lights_Head", "Lights_Brake"]

func run(t, args) -> void:
	var id := StringName(args[0]) if args.size() > 0 else &"supercar"
	var game = load("res://scenes/main.tscn").instantiate()
	game.map_id = &"test"
	t.root.add_child(game)
	for i in 5: await t.physics_frame
	game.start(id)
	game.controls.set_physics_process(false)
	for i in 60: await t.physics_frame
	var car: Car = game.car
	var spec := car.spec
	var found := car.get_children().filter(func(c): return c is CarModel)
	t.check(found.size() == 1, "the %s uses the detailed model" % id)
	if found.is_empty():
		game.queue_free()
		return
	var m: CarModel = found[0]
	var wanted := NODES.duplicate()
	for c in ["FL", "FR", "RL", "RR"] + (["ML", "MR"] if id == &"offroad" else []): wanted.append_array(["Wheel_" + c, "Caliper_" + c])
	var missing := wanted.filter(func(n): return m.part(n) == null)
	t.check(missing.is_empty(), "all parts are there %s" % [missing])
	var triangles := 0
	var words := []
	t.check(m.paint_index == CarModel.FIRST_PAINT.get(id, 0), "it starts in its own colour (%s)" % CarModel.PAINTS[m.paint_index][0])
	for n in m.find_children("*", "MeshInstance3D", true, false).filter(func(x): return x.visible):      # drops are drawn only in the cockpit
		words.append(String(n.name))
		for s in n.mesh.get_surface_count():
			triangles += n.mesh.surface_get_array_index_len(s) / 3
			words.append(n.mesh.surface_get_material(s).resource_name)
			t.check(n.get_surface_override_material(s) != null, "%s: '%s' has one of the game's materials" % [n.name, n.mesh.surface_get_material(s).resource_name]) if n.get_surface_override_material(s) == null else null
	if id != &"supercar":        # a normal that points away from its own face shines pure white
		var wrong := 0
		for n in [m.part("Body"), m.part("Glass")]:
			for s in n.mesh.get_surface_count():
				var d: Array = n.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = d[Mesh.ARRAY_VERTEX]
				var no: PackedVector3Array = d[Mesh.ARRAY_NORMAL]
				var ix: PackedInt32Array = d[Mesh.ARRAY_INDEX]
				for i in range(0, ix.size(), 3):
					var face := (v[ix[i + 2]] - v[ix[i]]).cross(v[ix[i + 1]] - v[ix[i]])
					if face.length() < 2e-6: continue        # slivers under 1 square millimetre
					face = face.normalized()
					if minf(face.dot(no[ix[i]]), minf(face.dot(no[ix[i + 1]]), face.dot(no[ix[i + 2]]))) < -0.05: wrong += 1
		t.check(wrong < triangles / 2000, "the shading follows the surface (%d faces shaded the wrong way)" % wrong)
	t.check(triangles < 330000, "light enough to draw (%d triangles)" % triangles)
	t.check(not words.any(func(w): return ["nissan", "gtr", "gt-r", "nismo", "aston", "martin", "vantage", "mercedes", "benz", "brabus", "amg", "logo", "badge"].any(func(b): return b in w.to_lower())), "no badge or brand among the parts")
	var along := 0.0
	var across := 0.0
	var ground := 0.0
	for i in car.wheels.size():
		var hub: Vector3 = m.hub(i)
		along = maxf(along, absf(hub.z - car.wheels[i].local.z))
		across = maxf(across, absf(hub.x - car.wheels[i].local.x))
		ground = maxf(ground, absf(hub.y - m.radius(i) + spec.cg_height))
	t.check(along < 0.03, "axles sit where the physics has them (%.3f m off)" % along)
	t.check(across < 0.08, "wheels sit close to the physics track (%.3f m off)" % across)
	t.check(ground < 0.01, "tyres touch the ground at rest (%.3f m off)" % ground)
	var box: AABB = m.part("Body").mesh.get_aabb()
	t.check(absf(box.size.z - spec.size.z) < spec.size.z * 0.02, "length %.2f m matches the spec" % box.size.z)
	# the solid box must cover the body, or the nose pokes through walls
	var front := 0.0
	var back := 0.0
	for c in car.get_children():
		if c is CollisionShape3D:
			front = minf(front, c.position.z - c.shape.size.z * 0.5)
			back = maxf(back, c.position.z + c.shape.size.z * 0.5)
	t.check(absf(front - box.position.z) < 0.08 and absf(back - box.end.z) < 0.08, "the solid box covers nose and tail (%.2f, %.2f)" % [front - box.position.z, back - box.end.z])
	t.check(game.track.is_ancestor_of(m) == false and m.part("Body").layers == 2, "the car is on its own layer, so its reflections leave it out")

	# the reflection must stay alive at a standstill too: clouds move
	var seen := {}
	for i in 40:
		await t.process_frame
		seen[m.reflection_spot()] = true
	t.check(seen.size() >= 2, "the reflection keeps refreshing while the car stands")
	# lights
	car.brake = 0.0
	await t.process_frame
	var dim: float = m.brake_glow()
	car.brake = 1.0
	for i in 3: await t.process_frame
	t.check(m.brake_glow() > dim * 4.0, "brake lights brighten")
	# brake heat
	t.check(m.heat[0] < 100.0, "discs start cold")
	for i in 240: m.warm(1.0 / 60.0, 1.0, 60.0)
	var hot: float = m.heat[0]
	t.check(hot > 500.0 and hot < 1000.0, "four seconds of hard braking from speed make the front discs glow (%d degrees)" % hot)
	t.check(m.heat[2] < hot, "rear discs stay cooler")
	for i in 3600: m.warm(1.0 / 60.0, 0.0, 40.0)
	t.check(m.heat[0] < 200.0, "a minute of driving cools them (%d degrees)" % m.heat[0])
	# steering
	car.brake = 0.0
	car.steer = 1.0
	for i in 10: await t.physics_frame
	await t.process_frame
	t.check(m.part("Wheel_FR").global_basis.x.dot(car.global_basis.z) > 0.1, "front wheels turn right")
	car.steer = 0.15   # at full lock its top has gone round to the other side
	for i in 5: await t.physics_frame
	await t.process_frame
	var top: Vector3 = car.global_basis.inverse() * -m.part("SteeringWheel").global_basis.z
	t.check(top.x > 0.2 and top.y > 0.2, "the steering wheel turns right too")
	car.steer = 0.0
	# dirt
	var clean: float = m.dirt
	for i in 600: m.soil(1.0 / 60.0, &"sand", 30.0)
	t.check(clean < 0.1 and m.dirt > clean + 0.1 and m.dirt < 0.8, "ten seconds on sand leave dirt (%.2f)" % m.dirt)
	# paint
	t.check(CarModel.PAINTS.size() == 8, "eight colours")
	var before: Color = m.paint()
	game.next_paint()
	t.check(m.paint() != before, "another colour")
	var chosen: Color = m.paint()
	game.load_car(&"gt" if id != &"gt" else &"supercar")
	game.load_car(id)
	m = game.car.get_children().filter(func(c): return c is CarModel)[0]
	t.check(m.paint() == chosen, "the colour is kept after a car change")
	# cockpit
	for i in 3: game.next_camera()
	t.check(game.camera.mode == ChaseCamera.Mode.CHASE, "three cameras, then the first again")
	for i in 2: game.next_camera()
	for i in 5: await t.process_frame
	t.check(game.camera.mode == ChaseCamera.Mode.COCKPIT, "the third camera is the cockpit")
	var eye: Vector3 = game.car.global_transform.affine_inverse() * game.camera.global_position
	var screen: Vector3 = m.part("Dials").global_transform.origin
	screen = game.car.global_transform.affine_inverse() * screen
	var wheel: Vector3 = game.car.global_transform.affine_inverse() * m.part("SteeringWheel").global_transform.origin
	t.check(absf(eye.x - wheel.x) < 0.04 and eye.z - screen.z > 0.5 and eye.z - screen.z < 0.95 and eye.y - screen.y > 0.08 and eye.y - screen.y < 0.3, "the eye is at the driver's head (eye %s, screen %s)" % [eye, screen])
	t.check(eye.y + spec.cg_height < box.end.y - 0.12, "and below the roof")
	t.check(roofed(m, game.car.global_transform * eye), "a roof can be seen from inside")
	var gaps := 0
	var sill := 36 if id == &"offroad" else 22      # how far below the eye the windows end, in hundredths: high up in the 6x6
	for side in [eye.x * 1.2, 1.1]:        # beside the driver, and across to the other door
		for down in range(sill, sill + 18, 2):
			for ahead in [-0.5, -0.3, -0.1]:
				if not walled(m, game.car.global_transform * eye, game.car.global_basis * Vector3(side, -down * 0.01, ahead)): gaps += 1
	t.check(gaps == 0, "the doors below the windows are closed from inside (%d gaps)" % gaps)
	t.check(m.dials_on(), "the dials run in the cockpit")
	# behind the driver there is only a headrest, on the bonnet only the windscreen: looking back happens from outside
	for mode in [ChaseCamera.Mode.HOOD, ChaseCamera.Mode.COCKPIT]:
		game.camera.mode = mode
		game.camera.look_back = true
		for i in 3: await t.process_frame
		var spot: Vector3 = game.car.global_transform.affine_inverse() * game.camera.global_position
		t.check(spot.z < -3.0 and game.camera.global_basis.z.dot(-game.car.global_basis.z) > 0.8, "looking back from camera %d shows the road behind the car (%s)" % [mode, spot])
		game.camera.look_back = false
		for i in 2: await t.process_frame
	game.next_camera()
	for i in 2: await t.process_frame
	t.check(not m.dials_on(), "and rest outside it")
	game.car.spec.eye = Vector3.ZERO
	game.camera.mode = ChaseCamera.Mode.HOOD
	game.next_camera()
	t.check(game.camera.mode == ChaseCamera.Mode.CHASE, "a car without a cabin skips the cockpit")
	game.queue_free()

## Whether something above this spot faces down: surfaces are only drawn from their front.
func roofed(m: CarModel, from: Vector3) -> bool:
	return walled(m, from, Vector3.UP)

func walled(m: CarModel, from: Vector3, way: Vector3) -> bool:
	for n in [m.part("Body"), m.part("Interior")]:
		var at: Vector3 = n.global_transform.affine_inverse() * from
		var d: Vector3 = n.global_basis.inverse() * way
		var f: PackedVector3Array = n.mesh.get_faces()
		for i in range(0, f.size(), 3):
			if Geometry3D.ray_intersects_triangle(at, d, f[i], f[i + 1], f[i + 2]) != null and (f[i + 2] - f[i]).cross(f[i + 1] - f[i]).dot(d) < 0.0: return true
	return false
