class_name BikeModel
extends CarModel
## A motorbike with its rider: fork and bars turn, the front wheel dives along the fork, the swingarm swings.
## The model comes from tools/prepare_bikes.py. The bike keeps its own colours; "paint" is the colour of the rider's leathers.

const DIRT_SHOWS := 0.10
const PLATES := {&"s1000rr": [Vector3(0, 0.8065, 0.974), Vector3(0, 0.103, -0.050), Vector2(0.172, 0.112), 0.006], &"ninja": [Vector3(0, 0.655, 1.056), Vector3(0, 0.205, -0.064), Vector2(0.166, 0.130), 0.010]}      # middle, upwards, size, how far in front
const THIN_DISC := 700.0      # joules per degree; a bike's discs are light
var bike: Bike
var rider: Rider
var _fork: Node3D
var _low: Node3D
var _swing: Node3D
var _foot: Vector3            # a point on the steering axis
var _axis: Vector3            # upwards along it
var _pivot: Vector3
var _hot: Array = []          # [disc material, wheel]
var _coat: Array = []         # [mesh, dirt]
var _tail := StandardMaterial3D.new()
var _coated := false
var _visor := MeshInstance3D.new()      # rain on the helmet's visor, before the camera
var _visor_mat := ShaderMaterial.new()

func _ready() -> void:
	bike = get_parent()
	car = bike
	_model = load(SCENES[car.spec.id]).instantiate()
	add_child(_model)
	_model.position.y = -car.spec.cg_height
	heat.resize(2)
	heat.fill(20.0)
	for c in corners():
		_wheels.append(part("Wheel_" + c))
		_hubs.append(_wheels[-1].position)
	_fork = part("Fork")
	_low = part("ForkLow")
	_swing = part("Swing")
	_foot = _fork.position
	_pivot = _swing.position
	_axis = (part("Axis").position - _foot).normalized()
	if paint_index < 0: paint_index = FIRST_PAINT.get(car.spec.id, 0)
	_make_materials()
	_dials = BikeDials.new()
	_make_dials()
	_make_probe()
	_make_ground_shade()
	_make_headlight()
	_make_visor()
	_make_plate()
	rider = Rider.new()
	rider.bike = bike
	rider.model = self
	_model.add_child(rider)
	set_paint(paint_index)

func set_paint(i: int) -> void:
	paint_index = posmod(i, PAINTS.size())
	if rider: rider.wear(paint())

func brake_glow() -> float:
	return _tail.emission_energy_multiplier

func drops_shown() -> bool:
	return _visor.visible

func wiping() -> bool:
	return false

func _make_visor() -> void:
	var pane := QuadMesh.new()
	pane.size = Vector2(0.62, 0.35)
	_visor.mesh = pane
	_visor_mat.shader = load("res://weather/visor.gdshader")
	_visor_mat.render_priority = 20
	_visor.material_override = _visor_mat
	_visor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visor.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_visor.visible = false

func _rain(dt: float, inside: bool) -> void:
	_visor.visible = inside and Weather.falling > 0.0
	if not _visor.visible: return
	var cam := get_viewport().get_camera_3d()
	if _visor.get_parent() != cam:
		if _visor.get_parent(): _visor.get_parent().remove_child(_visor)
		cam.add_child(_visor)
		_visor.position = Vector3(0, 0, -0.15)
	var v := car.linear_velocity.length()
	_run = fmod(_run + dt * (0.15 + v * 0.10), 1000.0)
	for pair in [["amount", clampf(Weather.falling * 1.2, 0.0, 1.0)], ["run", _run], ["beat", Weather.clock], ["wind", clampf(v / 40.0, 0.0, 1.0)]]: _visor_mat.set_shader_parameter(pair[0], pair[1])

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_visor): _visor.queue_free()

## Where a hand holds on, in the model's space: middle of the grip and the way along it towards the bike.
func grip(side: String) -> Array:
	var at := part("Grip_" + side)
	var turned := _fork.transform
	return [turned * at.position, turned.basis * (at.position - part("GripEnd_" + side).position).normalized()]

func spot(n: String) -> Vector3:
	return part(n).position

func _make_materials() -> void:
	var glass := ShaderMaterial.new()
	glass.shader = load("res://pbr_material/car_glass.gdshader")
	var clear := glass.duplicate() as ShaderMaterial
	clear.set_shader_parameter(&"cover", 1.0)
	var red_cover := clear.duplicate() as ShaderMaterial
	red_cover.set_shader_parameter(&"tint", Color(0.55, 0.01, 0.008))
	red_cover.set_shader_parameter(&"depth", 0.45)
	_tail.albedo_color = Color(0.35, 0.01, 0.008)
	_tail.emission_enabled = true
	_tail.emission = Color(1.0, 0.03, 0.015)
	_tail.roughness = 0.25
	var head := StandardMaterial3D.new()
	head.albedo_color = Color(0.8, 0.85, 0.9)
	head.emission_enabled = true
	head.emission = Color(0.86, 0.93, 1.0)
	head.emission_energy_multiplier = 5.0
	var use := {"glass": glass, "cover": clear, "lamp": clear, "red_cover": red_cover, "tail": _tail, "head": head, "mirror": _plain(Color(0.9, 0.9, 0.9), 0.03, 1.0)}
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var on_wheel: bool = node.name.begins_with("Wheel_")
		for s in node.mesh.get_surface_count():
			var own: Material = node.mesh.surface_get_material(s)
			var kind := own.resource_name
			if use.has(kind): node.set_surface_override_material(s, use[kind])
			elif kind == "ninja_001":
				var paint_mat := ShaderMaterial.new()
				paint_mat.shader = load("res://pbr_material/h2_paint.gdshader")
				paint_mat.set_shader_parameter(&"shift", node.position)
				node.set_surface_override_material(s, paint_mat)
			elif kind == "Material.002":       # the BMW's lacquer
				var gloss: StandardMaterial3D = own.duplicate()
				gloss.metallic = 0.0
				gloss.roughness = 0.32
				gloss.clearcoat_enabled = true
				gloss.clearcoat = 1.0
				gloss.clearcoat_roughness = 0.03
				node.set_surface_override_material(s, gloss)
			elif kind == "tyre" and car.spec.id == &"ninja":
				var tyre := ShaderMaterial.new()
				tyre.shader = load("res://pbr_material/bike_tyre.gdshader")
				var box: AABB = _surface_box(node.mesh, s)
				tyre.set_shader_parameter(&"radius", box.size.y * 0.5)
				tyre.set_shader_parameter(&"half_wide", box.size.x * 0.5)
				node.set_surface_override_material(s, tyre)
			elif on_wheel and (kind == "ninja_009" or kind.begins_with("disk")):
				var d := ShaderMaterial.new()
				d.shader = load("res://pbr_material/bike_disc.gdshader")
				var wide := _surface_box(node.mesh, s).size.y * 0.5
				d.set_shader_parameter(&"outer", wide)
				d.set_shader_parameter(&"band", wide * 0.23 if node.name == "Wheel_F" else wide * 0.30)
				node.set_surface_override_material(s, d)
				_hot.append([d, 0 if node.name == "Wheel_F" else 1])
		if node.name == "Glass" or node.name == "Dials": continue
		var dirty := ShaderMaterial.new()
		dirty.shader = load("res://pbr_material/bike_dirt.gdshader")
		dirty.set_shader_parameter(&"shift", node.position)
		_coat.append([node, dirty])
	part("Glass").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _surface_box(mesh: Mesh, s: int) -> AABB:
	var points: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
	var box := AABB(points[0], Vector3.ZERO)
	for p in points: box = box.expand(p)
	return box

func _make_plate() -> void:
	var file := "res://assets/cars/%s/plate.png" % car.spec.id
	if not ResourceLoader.exists(file): return
	var where: Array = PLATES[car.spec.id]
	var quad := QuadMesh.new()
	quad.size = where[2]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(file)
	m.roughness = 0.35
	quad.material = m
	var plate := MeshInstance3D.new()
	plate.mesh = quad
	var up: Vector3 = where[1].normalized()
	var out := Vector3.RIGHT.cross(up)
	plate.transform = Transform3D(Basis(Vector3.RIGHT, up, out), where[0] + out * float(where[3]))
	_model.add_child(plate)

func _make_headlight() -> void:
	_add_headlight(_model.position + Vector3(0, 0.80, -0.90))

func warm(dt: float, stop: float, speed: float) -> void:
	var s := car.spec
	for i in 2:
		var watts := s.brake_torque * (s.brake_front if i == 0 else 1.0 - s.brake_front) * 0.5 * stop * car.wheels[i].abs_mod * absf(speed) / s.wheel_radius      # half: two discs share the front, the rear one is small
		heat[i] = maxf(20.0, heat[i] + watts * dt / THIN_DISC - (heat[i] - 20.0) * (0.010 + 0.0015 * absf(speed)) * dt)

func _process(dt: float) -> void:
	var turn := Basis(_axis, -car.wheels[0].steer)
	var dive := _axis * (car.wheels[0].compression / _axis.y)
	_fork.transform = Transform3D(turn, _foot)
	_low.transform = Transform3D(turn, _foot + dive)
	_wheels[0].transform = Transform3D(turn * Basis(Vector3.RIGHT, -car.wheels[0].angle), _foot + turn * (_hubs[0] - _foot) + dive)
	var arm := _hubs[1] - _pivot
	var swing := Basis(Vector3.RIGHT, -asin(clampf(car.wheels[1].compression / arm.z, -0.5, 0.5)))
	_swing.transform = Transform3D(swing, _pivot)
	_wheels[1].transform = Transform3D(Basis(Vector3.RIGHT, -car.wheels[1].angle), _pivot + swing * arm)
	var stop := car.brake if car.powertrain.gear > 0 else car.throttle
	if bike.crashed: stop = 0.0
	_tail.emission_energy_multiplier = 7.0 if stop > 0.05 or car.handbrake > 0.05 else 1.2
	warm(dt, stop, car.speed_mps)
	for pair in _hot: pair[0].set_shader_parameter(&"glow", 2.2 * smoothstep(430.0, 720.0, heat[pair[1]]))
	if car.wheels[1].contact: soil(dt, car.wheels[1].surface, car.speed_mps)
	feel_weather(dt)
	var coated := dirt > DIRT_SHOWS
	if coated != _coated:
		_coated = coated
		for pair in _coat: pair[0].material_overlay = pair[1] if coated else null
	if coated:
		for pair in _coat:
			pair[1].set_shader_parameter(&"dirt", dirt)
			pair[1].set_shader_parameter(&"dirt_color", _soil)
	rider.soiled(dirt, _soil)
	_frame += 1
	if _frame % PROBE_FRAMES == 0: _probe.global_position = car.global_position + Vector3.UP * (0.6 + 0.01 * (_frame / PROBE_FRAMES % 2))
	var cam := get_viewport().get_camera_3d()
	var near := cam != null and cam.global_position.distance_to(global_position) < 2.5       # the screen can be read from behind the bike too
	_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS if near else SubViewport.UPDATE_DISABLED
	_dials.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
	_dials.heat = heat[0]
	var eyes := cam as ChaseCamera
	_rain(dt, eyes != null and eyes.car == car and eyes.mode == ChaseCamera.Mode.COCKPIT and not eyes.look_back and not bike.crashed)
