class_name CarEffects
extends Node3D
## Smoke, dust, thrown stones, sparks, exhaust flames and skid marks of one car. Everything is made once, at the start.

const DUST := {&"tarmac": Color(.80, .81, .83), &"wet": Color(.8, .84, .88), &"dusty": Color(.60, .52, .43), &"gravel": Color(.55, .49, .42), &"sand": Color(.72, .58, .40), &"grass": Color(.42, .37, .25), &"mud": Color(.24, .18, .12)}
var car: Car
var sparks_lit := 0
var flames_lit := 0
var _smoke: Array[GPUParticles3D] = []
var _stones: Array[GPUParticles3D] = []
var _spray: Array[GPUParticles3D] = []      # water thrown up by the rear wheels
var _sparks: Pool
var _flames: Pool
var _wait := 0.0
var _off := false
static var _shown := true

static func show_all(on: bool) -> void:
	_shown = on

static func shown() -> bool:
	return _shown

func _ready() -> void:
	car = get_parent()
	for i in car.wheels.size():
		_smoke.append(_make_smoke())
		_stones.append(_make_stones())
	for i in 2: _spray.append(_make_spray())
	var s := _make_sparks()
	_sparks = _pool_of(s, 5)
	var f := Flash.new()
	_flames = _pool_of(f, 8)

func _pool_of(sample: Node, size: int) -> Pool:
	var scene := PackedScene.new()
	scene.pack(sample)
	sample.free()
	var p := Pool.new(scene, size)
	add_child(p)
	return p

## Called by the sound whenever the exhaust pops, so flame and bang belong together.
## power: 0.3 a crackle .. 1 a bang. A bang comes out of most pipes, a crackle out of one or two.
func flame(power := 1.0) -> void:
	if not _shown: return
	var s := car.spec
	var pipes := s.pipes()
	pipes.shuffle()
	var length := 0.62 if s.bike else (0.70 if s.id == &"offroad" else 1.0)
	for i in pipes.size():
		if i > 0 and randf() > power * 0.8: continue
		var f: Flash = _flames.take()
		f.fire(power * (1.0 if i == 0 else randf_range(0.45, 1.0)), car, pipes[i], s.exhaust_wide, length)
		flames_lit += 1

func sparks(at: Vector3, way: Vector3) -> void:
	if not _shown: return
	var p: GPUParticles3D = _sparks.take()
	p.global_position = at
	p.reset_physics_interpolation()     # it was somewhere else a moment ago
	var m: ParticleProcessMaterial = p.process_material
	m.direction = (way.normalized() + Vector3.UP * 0.35).normalized()
	m.initial_velocity_min = 2.0 + way.length() * 0.35
	m.initial_velocity_max = 5.0 + way.length() * 0.8
	p.restart()
	sparks_lit += 1

## Every tick, not every picture: at 300 km/h and few pictures a second the points would lie too far apart to join.
func _physics_process(_dt: float) -> void:
	var marks: SkidMarks = get_tree().get_first_node_in_group(&"skid_marks")
	if marks == null or not _shown: return
	for i in car.wheels.size():
		var w := car.wheels[i]
		var mark := 0.0
		if w.contact:
			if w.surf.loose: mark = clampf(0.25 + w.slip_speed / 6.0, 0.0, 1.0) if absf(car.speed_mps) > 1.0 else 0.0
			else: mark = clampf((w.slip - 0.85) * 1.6, 0.0, 1.0) * clampf(w.slip_speed / 2.0, 0.0, 1.0)
			if not w.surf.loose: mark = maxf(mark, smoothstep(70.0, 105.0, w.temp) * clampf((w.slip - 0.2) * 2.5, 0.0, 0.8))      # hot rubber rubs off sooner
			if car.burnout and not w.front and not w.surf.loose: marks.burn(get_instance_id() * 8 + i, w.point, w.fwd, w.normal, car.spec.wheel_width * 0.95, clampf((w.temp - 30.0) / 70.0, 0.0, 1.0))
		if mark > 0.08: marks.lay(get_instance_id() * 8 + i, w.point, w.normal, car.spec.wheel_width * 0.95, mark, w.surf.loose)
		else: marks.lift(get_instance_id() * 8 + i)

func _process(dt: float) -> void:
	if not _shown:
		if not _off:
			for p in _smoke + _stones + _spray: p.emitting = false
			_off = true
		return
	_off = false
	for i in car.wheels.size():
		var w := car.wheels[i]
		var dust := 0.0
		var stones := 0.0
		if w.contact:
			if w.surf.loose:
				dust = clampf(absf(car.speed_mps) / 25.0 + w.slip_speed / 8.0, 0.0, 1.0)
				if w.surface != &"grass": stones = clampf(w.slip_speed / 6.0 + (absf(car.speed_mps) - 12.0) / 60.0, 0.0, 1.0)
			else:
				dust = clampf((w.slip_speed - 2.5) / 9.0, 0.0, 1.0) * clampf(w.slip - 0.9, 0.0, 1.0)
				if w.surface == &"dusty": dust = maxf(dust, clampf((absf(car.speed_mps) - 10.0) / 60.0, 0.0, 0.7))      # sand on the road flies up
			_smoke[i].global_position = w.point + Vector3.UP * 0.12
			(_smoke[i].draw_pass_1.surface_get_material(0) as ShaderMaterial).set_shader_parameter("tint", DUST[w.surface])
			_stones[i].global_position = w.point + Vector3.UP * 0.05
			(_stones[i].process_material as ParticleProcessMaterial).direction = (car.global_basis.z * signf(car.speed_mps + 0.01) + Vector3.UP * 0.7).normalized()
		for pair in [[_smoke[i], dust], [_stones[i], stones]]:
			pair[0].amount_ratio = pair[1]
			pair[0].emitting = pair[1] > 0.02
	for i in 2:
		var w := car.wheels[car.wheels.size() - 2 + i]
		var much := clampf((absf(car.speed_mps) - 7.0) / 38.0, 0.0, 1.0) if w.contact and w.surface == &"wet" else 0.0
		_spray[i].emitting = much > 0.0
		if much <= 0.0: continue
		_spray[i].amount_ratio = 0.35 + 0.65 * much
		_spray[i].global_position = w.point + Vector3.UP * 0.18 + car.global_basis.z * 0.35
		var p: ParticleProcessMaterial = _spray[i].process_material
		p.direction = (Vector3.UP * 0.55 + car.linear_velocity.normalized() * 0.8).normalized()      # the air drags it along behind the car
		p.initial_velocity_min = absf(car.speed_mps) * 0.10
		p.initial_velocity_max = 1.0 + absf(car.speed_mps) * 0.34
		(_spray[i].draw_pass_1.surface_get_material(0) as ShaderMaterial).set_shader_parameter("strength", 0.6 + 1.7 * much)
	_wait -= dt
	if car.scrape > 4.0 and _wait <= 0.0 and not Surfaces.get_surface(car.touch_on).loose:
		_wait = 0.07
		sparks(car.touch_at, car.linear_velocity * 0.7)

static func _emitter(amount: int, life: float) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.amount = amount
	g.lifetime = life
	g.local_coords = false
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 20, 80))
	return g

func _make_smoke() -> GPUParticles3D:
	var g := smoke_emitter()
	add_child(g)
	return g

static func smoke_emitter() -> GPUParticles3D:
	var g := _emitter(120, 1.7)
	g.amount_ratio = 0.0
	g.emitting = false
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3(0, 1, 0)
	p.spread = 40.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0.5, 0.45, 0.2)
	p.damping_min = 0.6
	p.damping_max = 1.4
	p.angle_max = 360.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.3))
	grow.add_point(Vector2(1, 1))
	var ct := CurveTexture.new()
	ct.curve = grow
	p.scale_curve = ct
	p.scale_min = 1.5
	p.scale_max = 3.4
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.08, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.30), Color(1, 1, 1, 0.0)])
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	p.color_ramp = gt
	g.process_material = p
	var m := ShaderMaterial.new()
	m.shader = load("res://particles/puff.gdshader")
	m.set_shader_parameter("puff_tex", puff_texture())
	var quad := QuadMesh.new()
	quad.material = m
	g.draw_pass_1 = quad
	return g

func spraying() -> bool:
	return _spray.any(func(p): return p.emitting)

func _make_spray() -> GPUParticles3D:
	var g := spray_emitter()
	add_child(g)
	return g

static func spray_emitter() -> GPUParticles3D:
	var g := smoke_emitter()
	g.amount = 150
	g.lifetime = 1.25
	var p: ParticleProcessMaterial = g.process_material
	p.spread = 26.0
	p.gravity = Vector3(0.9, -1.1, 0.4)
	p.damping_min = 3.0
	p.damping_max = 7.0
	p.scale_min = 2.0
	p.scale_max = 4.6
	var m: ShaderMaterial = g.draw_pass_1.surface_get_material(0)
	m.set_shader_parameter("tint", Color(0.92, 0.95, 0.98))
	m.set_shader_parameter("near", Vector2(1.0, 4.5))
	return g

func _make_stones() -> GPUParticles3D:
	var g := _emitter(30, 0.7)
	g.amount_ratio = 0.0
	g.emitting = false
	var p := ParticleProcessMaterial.new()
	p.spread = 24.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.5
	p.gravity = Vector3(0, -9.8, 0)
	p.angular_velocity_max = 700.0
	p.scale_min = 0.5
	p.scale_max = 1.6
	g.process_material = p
	var stone := SphereMesh.new()
	stone.radius = 0.011
	stone.height = 0.017
	stone.radial_segments = 5
	stone.rings = 2
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.32, 0.28, 0.23)
	m.roughness = 1.0
	stone.material = m
	g.draw_pass_1 = stone
	add_child(g)
	return g

func _make_sparks() -> GPUParticles3D:
	var g := _emitter(34, 0.45)
	g.one_shot = true
	g.emitting = false
	g.explosiveness = 0.75
	g.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var p := ParticleProcessMaterial.new()
	p.resource_local_to_scene = true     # each burst flies its own way
	p.spread = 22.0
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_min = 0.5
	p.scale_max = 1.3
	var shrink := CurveTexture.new()   # solid sparks cannot fade, so they shrink away
	shrink.curve = Curve.new()
	shrink.curve.add_point(Vector2(0, 1))
	shrink.curve.add_point(Vector2(0.6, 0.8))
	shrink.curve.add_point(Vector2(1, 0))
	p.scale_curve = shrink
	var cool := Gradient.new()
	cool.set_color(0, Color(1.0, 0.50, 0.16, 1.0))
	cool.set_color(1, Color(1.0, 0.18, 0.02, 1.0))
	var gt := GradientTexture1D.new()
	gt.gradient = cool
	p.color_ramp = gt
	g.process_material = p
	var streak := QuadMesh.new()
	streak.size = Vector2(0.0035, 0.10)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED   # solid, not transparent: only then does motion blur know how each spark moves
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(3.2, 3.2, 3.2)
	streak.material = m
	g.draw_pass_1 = streak
	return g

static var _puff: ImageTexture
static func puff_texture() -> ImageTexture:
	if _puff == null:
		var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
		var n := FastNoiseLite.new()
		n.frequency = 0.03
		for y in 128:
			for x in 128:
				var d := Vector2(x - 63.5, y - 63.5).length() / 64.0
				var a := clampf((1.0 - d) * 1.3 + n.get_noise_2d(x, y) * 0.55 * (1.0 - d) , 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a * a * smoothstep(1.0, 0.7, d)))
		img.generate_mipmaps()
		_puff = ImageTexture.create_from_image(img)
	return _puff
