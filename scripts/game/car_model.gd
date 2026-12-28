class_name CarModel
extends Node3D
## A detailed car: moves the wheels, lights the lamps, heats the discs, gathers dirt, reflects its surroundings.
## The model's origin lies on the road under the centre of gravity (see tools/prepare_*.py).

const SCENES := {&"supercar": "res://assets/cars/supercar/supercar.glb", &"gt": "res://assets/cars/gt/gt.glb",
	&"rally": "res://assets/cars/rally/rally.glb", &"offroad": "res://assets/cars/offroad/offroad.glb",
	&"s1000rr": "res://assets/cars/s1000rr/s1000rr.glb", &"ninja": "res://assets/cars/ninja/ninja.glb"}
const RIMS := {&"gt": Color(0.075, 0.077, 0.082), &"rally": Color(0.78, 0.78, 0.76), &"offroad": Color(0.045, 0.046, 0.048)}      # wheels of their own colour; the others follow the paint
const PAINTS := [
	["Goblin green", Color(0.10, 0.36, 0.05)], ["Sunset orange", Color(0.80, 0.27, 0.01)], ["Signal red", Color(0.58, 0.015, 0.012)], ["Deep blue", Color(0.02, 0.09, 0.42)],
	["Pearl white", Color(0.80, 0.81, 0.80)], ["Graphite", Color(0.17, 0.18, 0.20)], ["Solar yellow", Color(0.88, 0.60, 0.01)], ["Violet", Color(0.24, 0.04, 0.38)],
]
const FIRST_PAINT := {&"gt": 3, &"rally": 1, &"offroad": 4, &"s1000rr": 3, &"ninja": 0}
const CORNERS := {2: ["F", "R"], 4: ["FL", "FR", "RL", "RR"], 6: ["FL", "FR", "ML", "MR", "RL", "RR"]}      # by number of wheels, in the order of Car.wheels
const SOILING := {&"sand": 0.022, &"gravel": 0.016, &"mud": 0.06, &"grass": 0.010, &"tarmac": 0.0002, &"wet": 0.002, &"dusty": 0.006}   # per second at 30 m/s
const DISC_HEAT := 2000.0     # joules to warm one disc's surface by a degree
const PROBE_FRAMES := 8       # the reflection is redrawn one side per frame, so it needs six

var car: Car
var heat: Array[float] = []
var dirt := 0.03
var paint_index := -1
var _model: Node3D
var _hubs: Array[Vector3] = []
var _wheels: Array[Node3D] = []
var _calipers: Array[Node3D] = []
var _discs: Array[ShaderMaterial] = []
var _body := ShaderMaterial.new()
var _rims := ShaderMaterial.new()
var _carbon := ShaderMaterial.new()
var _brake := ShaderMaterial.new()
var _head := ShaderMaterial.new()
var _steering: Node3D
var _steering_rest: Basis
var _screen := SubViewport.new()
var _dials: CarDials
var _probe := ReflectionProbe.new()
var _frame := 0
var _drops: MeshInstance3D       # the glass as seen from inside in the rain
var _drop_mat := ShaderMaterial.new()
var _run := 0.0
var _soil := Color(0.45, 0.36, 0.25)

static func has(id: StringName) -> bool:
	return SCENES.has(id) and ResourceLoader.exists(SCENES[id])     # the public source leaves some models out

func _ready() -> void:
	car = get_parent()
	_model = load(SCENES[car.spec.id]).instantiate()
	add_child(_model)
	_model.position.y = -car.spec.cg_height
	heat.resize(car.wheels.size())
	heat.fill(20.0)
	for c in corners():
		_wheels.append(part("Wheel_" + c))
		_calipers.append(part("Caliper_" + c))
		_hubs.append(_wheels[-1].position)
	_steering = part("SteeringWheel")
	_steering_rest = _steering.basis
	if paint_index < 0: paint_index = FIRST_PAINT.get(car.spec.id, 0)
	_make_materials()
	_make_dials()
	_make_probe()
	_make_ground_shade()
	_make_headlight()
	_make_drops()
	set_paint(paint_index)

func part(n: String) -> Node3D:
	return _model.find_child(n, true, false)

func corners() -> Array:
	return CORNERS[car.wheels.size()]

## Wheel centre in the car's space, at rest.
func hub(i: int) -> Vector3:
	return _model.position + _hubs[i]

func radius(i: int) -> float:
	return part("Wheel_" + corners()[i]).mesh.get_aabb().size.y * 0.5

func paint() -> Color:
	return PAINTS[paint_index][1]

func set_paint(i: int) -> void:
	paint_index = posmod(i, PAINTS.size())
	_body.set_shader_parameter(&"paint", paint())
	_rims.set_shader_parameter(&"paint", RIMS.get(car.spec.id, paint()))

func reflection_spot() -> Vector3:
	return _probe.global_position

func reflects() -> int:
	return _probe.cull_mask

func brake_glow() -> float:
	return _brake.get_shader_parameter(&"energy")

func dials_on() -> bool:
	return _screen.render_target_update_mode != SubViewport.UPDATE_DISABLED

func _plain(color: Color, rough: float, metal := 0.0, grain := 0.0, size := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if grain > 0.0:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_CELLULAR
		n.frequency = 0.05
		var t := NoiseTexture2D.new()
		t.noise = n
		t.seamless = true
		t.as_normal_map = true
		t.bump_strength = 6.0
		t.generate_mipmaps = true
		m.normal_enabled = true
		m.normal_scale = grain
		m.normal_texture = t
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * size
	return m

func _make_materials() -> void:
	var folder: String = SCENES[car.spec.id].get_base_dir()
	var sheet: Texture2D = load(folder + "/body_color.png")
	for m in [_body, _rims]:
		m.shader = load("res://pbr_material/car_paint.gdshader")
		m.set_shader_parameter(&"color_map", sheet)
		m.set_shader_parameter(&"orm_map", load(folder + "/body_orm.png"))
	_rims.set_shader_parameter(&"wheel", true)
	for pair in [[_brake, Color(1.0, 0.03, 0.015)], [_head, Color(0.86, 0.93, 1.0)]]:
		pair[0].shader = load("res://pbr_material/car_light.gdshader")
		pair[0].set_shader_parameter(&"color_map", sheet)
		pair[0].set_shader_parameter(&"tint", pair[1])
	_brake.set_shader_parameter(&"energy", 1.5)
	_head.set_shader_parameter(&"energy", 5.0)
	var glass := ShaderMaterial.new()
	glass.shader = load("res://pbr_material/car_glass.gdshader")
	var clear := glass.duplicate() as ShaderMaterial
	clear.set_shader_parameter(&"cover", 1.0)
	var red_cover := clear.duplicate() as ShaderMaterial
	red_cover.set_shader_parameter(&"tint", Color(0.55, 0.01, 0.008))
	red_cover.set_shader_parameter(&"depth", 0.45)
	_carbon.shader = load("res://pbr_material/carbon.gdshader")
	var tyre := _plain(Color(0.022, 0.022, 0.023), 0.86)
	tyre.normal_enabled = true
	tyre.normal_texture = load(folder + "/tyre_normal.png")
	tyre.ao_enabled = true
	tyre.ao_texture = load(folder + "/tyre_ao.png")
	var use := {
		"body": _body, "glass": glass, "tyre": tyre, "brake_light": _brake, "head_light": _head, "carbon": _plain(Color(0.050, 0.052, 0.056), 0.40),
		"seat": _plain(Color(0.30, 0.115, 0.045), 0.55, 0.0, 0.2, 9.0), "leather": _plain(Color(0.095, 0.092, 0.092), 0.55, 0.0, 0.2, 9.0),
		"suede": _plain(Color(0.085, 0.085, 0.090), 0.92, 0.0, 0.2, 30.0), "carpet": _plain(Color(0.045, 0.045, 0.048), 1.0, 0.0, 0.4, 24.0),
		"metal": _plain(Color(0.60, 0.60, 0.61), 0.28, 1.0), "black": _plain(Color(0.030, 0.030, 0.032), 0.35), "red": _plain(Color(0.55, 0.015, 0.01), 0.45),
		"belt": _plain(Color(0.035, 0.035, 0.037), 0.8), "mirror": _plain(Color(0.9, 0.9, 0.9), 0.03, 1.0),
		"rim": _rims, "weave": _carbon, "cover": clear, "red_cover": red_cover, "gloss": _plain(Color(0.012, 0.012, 0.013), 0.12), "trim": _plain(Color(0.022, 0.022, 0.024), 0.62),
		"accent": _plain(Color(0.62, 0.035, 0.015), 0.25), "lamp": _plain(Color(0.33, 0.34, 0.36), 0.22, 0.9), "screen_off": _plain(Color(0.006, 0.007, 0.009), 0.10),
	}
	if ResourceLoader.exists(folder + "/plate.png"):
		use.plate = _plain(Color.WHITE, 0.45)
		use.plate.albedo_texture = load(folder + "/plate.png")
	if ResourceLoader.exists(folder + "/number.png"):
		use.number = _plain(Color.WHITE, 0.40)
		use.number.albedo_texture = load(folder + "/number.png")
		use.number.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	for k in use:
		if use[k] is StandardMaterial3D: use[k].vertex_color_use_as_albedo = true      # baked shading, where a model has it
	for k in ["gloss", "trim", "lamp"]: use[k].cull_mode = BaseMaterial3D.CULL_DISABLED      # lamp housings are seen from their inside
	for k in ["carbon", "seat", "leather", "suede", "carpet", "black", "belt", "tyre"]: use[k].metallic_specular = 0.32   # the reflection is the one outside the car, too bright for in here
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var on_wheel: bool = node.name.begins_with("Wheel_") or node.name.begins_with("Caliper_")
		for s in node.mesh.get_surface_count():
			var kind: String = node.mesh.surface_get_material(s).resource_name
			if kind == "disc":
				var d := ShaderMaterial.new()
				d.shader = load("res://pbr_material/brake_disc.gdshader")
				node.set_surface_override_material(s, d)
			elif use.has(kind):
				node.set_surface_override_material(s, _rims if on_wheel and kind == "body" else use[kind])
	for w in _wheels:
		for s in w.mesh.get_surface_count():
			if w.mesh.surface_get_material(s).resource_name == "disc": _discs.append(w.get_surface_override_material(s))
	part("Glass").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _make_dials() -> void:
	_screen.size = Vector2i(800, 216) if not car.spec.bike else Vector2i(640, 384)
	_screen.disable_3d = true
	_screen.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_screen)
	if _dials == null: _dials = CarDials.new()
	_dials.car = car
	_dials.size = _screen.size
	_dials.process_mode = Node.PROCESS_MODE_DISABLED
	_screen.add_child(_dials)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.BLACK
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission_texture = _screen.get_texture()
	m.emission_energy_multiplier = 1.6
	part("Dials").set_surface_override_material(0, m)

## Draws the surroundings for the paint and glass, one side per frame. Only the car uses it, and it does not see the car.
func _make_probe() -> void:
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_probe.size = Vector3(80, 40, 80)
	_probe.reflection_mask = 2
	_probe.cull_mask = 0xFFFFF & ~2 & ~Scatter.LAYER   # thousands of plants cost 10 ms to sort through and hardly show in paint
	_probe.max_distance = 500.0
	_probe.mesh_lod_threshold = 8.0
	_probe.top_level = true
	add_child(_probe)
	_probe.global_position = car.global_position + Vector3.UP * 0.6

## Darkens the road below the car, where hardly any sky light reaches.
func _make_ground_shade() -> void:
	var d := Decal.new()
	d.texture_albedo = load(SCENES[car.spec.id].get_base_dir() + "/ground_shade.png")
	d.size = Vector3(9.6, 0.9, 9.6) if not car.spec.bike else Vector3(3.2, 0.5, 3.2)
	d.albedo_mix = 0.85
	d.upper_fade = 0.4
	d.lower_fade = 0.4
	d.cull_mask = 0xFFFFF & ~2
	add_child(d)
	d.position = Vector3(0, -car.spec.cg_height, -car.spec.body_ahead)

var _headlight: SpotLight3D

func _make_headlight() -> void:
	_add_headlight(_model.position + Vector3(0, 0.52, part("Lights_Head").mesh.get_aabb().position.z - 0.05))

func _add_headlight(at: Vector3) -> void:
	var l := SpotLight3D.new()
	l.light_color = Color(0.88, 0.94, 1.0)
	l.light_energy = 5.0
	l.light_volumetric_fog_energy = 0.0
	_headlight = l
	l.spot_range = 55.0
	l.spot_angle = 32.0
	l.spot_angle_attenuation = 1.6
	l.light_cull_mask = 0xFFFFF & ~2
	add_child(l)
	l.position = at
	l.rotation.x = deg_to_rad(-3.5)

## Where the windscreen stands, on the model: middle of its lower and upper edge, half its width at the bottom.
func windscreen() -> Dictionary:
	var eye := car.spec.eye + Vector3.UP * car.spec.cg_height
	var glass := part("Glass") as MeshInstance3D
	var spots := PackedVector3Array()
	var inner := 0      # faces towards the driver: the pane has a tinted layer inside
	for s in glass.mesh.get_surface_count():
		if glass.mesh.surface_get_material(s).resource_name != "glass": continue      # lamp and mirror covers
		var arrays := glass.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in v.size():
			if n[i].z > 0.25 and n[i].y < -0.1 and v[i].z < eye.z + 0.1 and v[i].z > eye.z - 1.7 and v[i].y > eye.y - 0.6: inner += 1
			if n[i].z < -0.25 and n[i].y > 0.1 and v[i].z < eye.z + 0.1 and v[i].z > eye.z - 1.7 and v[i].y > eye.y - 0.6: spots.append(glass.transform * v[i])
	var low := Vector3.INF
	var high := -Vector3.INF
	var half := 0.0
	for p in spots:
		if absf(p.x) > 0.18: continue
		if p.y < low.y: low = p
		if p.y > high.y: high = p
	for p in spots:
		if absf(p.y - low.y) < 0.14 and p.z < low.z + 0.45 and p.z > low.z - 0.1: half = maxf(half, absf(p.x))
	return {"base": Vector3(0, low.y, low.z), "top": Vector3(0, high.y, high.z), "half": half, "tinted": inner > spots.size() / 3}

func _make_drops() -> void:
	var s := windscreen()
	var glass := part("Glass") as MeshInstance3D
	_drops = MeshInstance3D.new()
	var panes := ArrayMesh.new()
	for i in glass.mesh.get_surface_count():
		if glass.mesh.surface_get_material(i).resource_name == "glass": panes.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, glass.mesh.surface_get_arrays(i))
	_drops.mesh = panes
	_drop_mat.shader = load("res://weather/windscreen.gdshader")
	_drop_mat.render_priority = 20      # after the rain outside
	_drops.material_override = _drop_mat
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drops.visible = false
	glass.get_parent().add_child(_drops)
	_drops.transform = glass.transform
	for pair in [["base", s.base], ["up_way", (s.top - s.base).normalized()], ["half_width", s.half], ["height", s.base.distance_to(s.top)], ["dim", 0.46 if s.tinted else 1.0]]: _drop_mat.set_shader_parameter(pair[0], pair[1])

func drops_shown() -> bool:
	return _drops.visible

func wiping() -> bool:
	return Weather.falling > 0.05

## Drops on the glass and the wipers; the wind takes the drops up the windscreen from about 50 km/h on, below that they run down.
func _rain(dt: float, inside: bool) -> void:
	_drops.visible = inside and Weather.falling > 0.0
	if not _drops.visible: return
	_run = fmod(_run + dt * (car.linear_velocity.length() * 0.018 - 0.25) * 0.55, 1000.0)
	for pair in [["amount", clampf(Weather.falling * 1.2, 0.0, 1.0)], ["run", _run], ["beat", Weather.clock], ["stroke", Weather.STROKE]]: _drop_mat.set_shader_parameter(pair[0], pair[1])

## Turns braking work into disc temperature and lets the air take it away.
func warm(dt: float, brake: float, speed: float) -> void:
	var s := car.spec
	for i in heat.size():
		var share := (s.brake_front if i < 2 else (1.0 - s.brake_front) / s.rear_axles) * 0.5
		var watts := s.brake_torque * share * brake * car.wheels[i].abs_mod * absf(speed) / s.wheel_radius
		heat[i] = maxf(20.0, heat[i] + watts * dt / DISC_HEAT - (heat[i] - 20.0) * (0.008 + 0.0012 * absf(speed)) * dt)

func soil(dt: float, ground: StringName, speed: float) -> void:
	var more: float = SOILING.get(ground, 0.0) * minf(absf(speed) / 30.0, 1.5) * dt * (1.0 - dirt)
	dirt += more
	_soil = _soil.lerp(CarEffects.DUST.get(ground, _soil) * 0.8, clampf(more * 6.0, 0.0, 1.0))

## Rain washes the paint, a dust storm powders it, and both show the beams of the lamps.
func feel_weather(dt: float) -> void:
	_headlight.light_volumetric_fog_energy = Weather.beams
	if maxf(Weather.falling, Weather.blowing) <= 0.0 or Surfaces.sheltered(car.global_position): return
	dirt = lerpf(dirt, minf(dirt, 0.03), 1.0 - exp(-0.025 * Weather.falling * dt))
	if dirt >= 0.6: return
	var more := 0.007 * Weather.blowing * (0.6 - dirt) * dt
	dirt += more
	_soil = _soil.lerp(CarEffects.DUST[&"dusty"] * 0.8, clampf(more * 6.0, 0.0, 1.0))

func beam_strength() -> float:
	return _headlight.light_volumetric_fog_energy

func _process(dt: float) -> void:
	for i in _wheels.size():
		var w := car.wheels[i]
		var turn := Basis(Vector3.UP, -w.steer)
		var at := _hubs[i] + Vector3.UP * w.compression
		_wheels[i].transform = Transform3D(turn * Basis(Vector3.RIGHT, -w.angle), at)
		_calipers[i].transform = Transform3D(turn, at)
	_steering.basis = _steering_rest * Basis(Vector3.UP, -car.wheels[0].steer * 7.0)   # its axis points at the driver
	var stop := car.brake if car.powertrain.gear > 0 else car.throttle
	_brake.set_shader_parameter(&"energy", 9.0 if stop > 0.05 else 1.5)
	warm(dt, stop, car.speed_mps)
	for i in _discs.size(): _discs[i].set_shader_parameter(&"heat", heat[i])
	if car.wheels[2].contact: soil(dt, car.wheels[2].surface, car.speed_mps)
	feel_weather(dt)
	for m in [_body, _rims, _carbon]:
		m.set_shader_parameter(&"dirt", dirt)
		m.set_shader_parameter(&"dirt_color", _soil)
	_frame += 1
	if _frame % PROBE_FRAMES == 0:   # any move redraws it; the little step up and down does so at a standstill
		_probe.global_position = car.global_position + Vector3.UP * (0.6 + 0.01 * (_frame / PROBE_FRAMES % 2))
	var cam := get_viewport().get_camera_3d() as ChaseCamera
	var inside := cam != null and cam.car == car and cam.mode == ChaseCamera.Mode.COCKPIT
	_screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS if inside else SubViewport.UPDATE_DISABLED
	_dials.process_mode = Node.PROCESS_MODE_INHERIT if inside else Node.PROCESS_MODE_DISABLED
	_rain(dt, inside)
	_dials.heat = maxf(heat[0], heat[1])
