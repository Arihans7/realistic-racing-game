class_name TestTrack
extends Track
## Stage 1 proving ground: a loop with a 1 km straight, plus skidpad, loose-surface lanes, a hill and a jump.

const ROAD_Y := 0.03
const WIDTH := 12.0

func _ready() -> void:
	spawn = Transform3D(Basis.IDENTITY, Vector3(0, ROAD_Y, -20))
	light = WorldLight.make(Weather.TABLE[first_weather])
	add_child(light)
	_ground()
	_loop()
	var dry := {"lines": 0.0, "half_width": 60.0}
	_disc(Vector3(-170, ROAD_Y, -140), 60.0, Materials.surface("asphalt", "road", dry), &"tarmac")
	var lanes := [
		[&"wet", Materials.surface("asphalt", "road", {"lines": 0.0, "half_width": 7.0, "wetness": 1.0})],
		[&"gravel", Materials.surface("gravel", "ground", {"tile": 2.5})],
		[&"mud", Materials.surface("mud", "ground", {"tile": 2.5})],
		[&"sand", Materials.surface("sand", "ground", {"tile": 3.0})]]
	for i in lanes.size():
		_patch(Vector3(-110 - i * 26, ROAD_Y, -430), Vector2(20, 260), lanes[i][1], lanes[i][0])
	var concrete := Materials.surface("concrete", "ground", {"tile": 3.0})
	_ramp([Vector2(0, 0), Vector2(60, 12), Vector2(90, 12), Vector2(150, 0)], Vector3(-60, 0, -330), 14.0, concrete)
	_ramp([Vector2(0, 0), Vector2(16, 1.0), Vector2(26, 2.6), Vector2(26.2, 0)], Vector3(-60, 0, -640), 12.0, concrete)
	_barriers()

func _body(shape: Shape3D, surface: StringName, at := Transform3D.IDENTITY) -> void:
	var b := StaticBody3D.new()
	b.set_meta(&"surface", surface)
	b.transform = at
	var c := CollisionShape3D.new()
	c.shape = shape
	b.add_child(c)
	add_child(b)

func _show(mesh: Mesh, material: Material, at := Transform3D.IDENTITY, shadows := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material
	m.transform = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m

func _ground() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(8000, 10, 8000)
	_body(box, &"grass", Transform3D(Basis.IDENTITY, Vector3(0, -5, 0)))
	var plane := PlaneMesh.new()
	plane.size = Vector2(8000, 8000)
	plane.subdivide_width = 40
	plane.subdivide_depth = 40
	_show(plane, Materials.surface("grass", "ground", {"tile": 3.2}))

func _loop() -> void:
	curve = Curve3D.new()
	curve.bake_interval = 2.0
	# point, tangent (out). The road is closed.
	for p in [
		[Vector3(0, 0, 0), Vector3(0, 0, -200)],
		[Vector3(0, 0, -900), Vector3(0, 0, -110)],
		[Vector3(110, 0, -1040), Vector3(70, 0, 0)],
		[Vector3(230, 0, -930), Vector3(0, 0, 60)],
		[Vector3(170, 0, -780), Vector3(0, 0, 55)],
		[Vector3(260, 0, -640), Vector3(20, 0, 60)],
		[Vector3(190, 0, -480), Vector3(-10, 0, 60)],
		[Vector3(250, 0, -300), Vector3(25, 0, 70)],
		[Vector3(240, 0, -60), Vector3(-20, 0, 70)],
		[Vector3(130, 0, 110), Vector3(-60, 0, 10)],
		[Vector3(0, 0, 0), Vector3(0, 0, -200)]]:
		curve.add_point(p[0] + Vector3.UP * ROAD_Y, -p[1] * (0.35 if p[0].z == 0.0 else 1.0), p[1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := curve.get_baked_points()
	var n := pts.size()
	var along := 0.0
	for i in n:
		var prev := pts[i - 1] if i > 0 else pts[n - 2]
		var next := pts[i + 1] if i < n - 1 else pts[1]
		var right := (next - prev).normalized().cross(Vector3.UP).normalized()
		if i > 0: along += pts[i].distance_to(pts[i - 1])
		for x in [-WIDTH * 0.5, WIDTH * 0.5]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(x, along) / 4.0)
			st.set_uv2(Vector2(x, along))
			st.add_vertex(pts[i] + right * x)
		if i < n - 1:
			var k := i * 2
			for j in [k, k + 2, k + 1, k + 1, k + 2, k + 3]: st.add_index(j)
	st.generate_tangents()
	var mesh := st.commit()
	_show(mesh, Materials.surface("asphalt", "road", {"half_width": WIDTH * 0.5}))
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true
	_body(shape, &"tarmac")

func _patch(at: Vector3, size: Vector2, material: Material, surface: StringName) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var p: Vector2 = c * size * 0.5
		st.set_normal(Vector3.UP)
		st.set_uv(p / 4.0)
		st.set_uv2(p)
		st.add_vertex(Vector3(p.x, 0, p.y))
	for j in [0, 1, 2, 1, 3, 2]: st.add_index(j)
	st.generate_tangents()
	_show(st.commit(), material, Transform3D(Basis.IDENTITY, at))
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, 1, size.y)
	_body(box, surface, Transform3D(Basis.IDENTITY, at - Vector3.UP * 0.5))

func _disc(at: Vector3, radius: float, material: Material, surface: StringName) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 97:
		var p := Vector2.from_angle(i / 96.0 * TAU) * radius if i < 96 else Vector2.ZERO
		st.set_normal(Vector3.UP)
		st.set_uv(p / 4.0)
		st.set_uv2(p)
		st.add_vertex(Vector3(p.x, 0, p.y))
	for i in 96:
		for j in [96, i, (i + 1) % 96]: st.add_index(j)
	st.generate_tangents()
	_show(st.commit(), material, Transform3D(Basis.IDENTITY, at))
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = 1.0
	_body(cyl, surface, Transform3D(Basis.IDENTITY, at - Vector3.UP * 0.5))
	for i in 24:
		_cone(at + Vector3(cos(i / 24.0 * TAU), 0, sin(i / 24.0 * TAU)) * 30.0)

## Solid block with the given side profile (distance along -Z, height).
func _ramp(profile: Array, at: Vector3, width: float, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var h := width * 0.5
	for i in profile.size() - 1:
		var a := Vector3(0, profile[i].y, -profile[i].x)
		var b := Vector3(0, profile[i + 1].y, -profile[i + 1].x)
		var l := Vector3(-h, 0, 0)
		var r := Vector3(h, 0, 0)
		var af := a * Vector3(1, 0, 1)
		var bf := b * Vector3(1, 0, 1)
		for v in [a + l, b + l, a + r, a + r, b + l, b + r, af + l, bf + l, a + l, a + l, bf + l, b + l, a + r, b + r, af + r, af + r, b + r, bf + r]:
			st.set_uv(Vector2(v.x, v.z) / 3.0)
			st.add_vertex(v)
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()
	var t := Transform3D(Basis.IDENTITY, at)
	_show(mesh, material, t, true)
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true
	_body(shape, &"tarmac", t)

func _cone(at: Vector3) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.03
	mesh.bottom_radius = 0.17
	mesh.height = 0.6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.24, 0.03)
	mat.roughness = 0.55
	_show(mesh, mat, Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.3), true)

func _barriers() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.35, 0.85, 3.8)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	var spots: Array[Transform3D] = []
	var length := curve.get_baked_length()
	for i in int(length / 4.0):
		var d := i * 4.0
		var a := curve.sample_baked(d)
		var dir := (curve.sample_baked(fmod(d + 4.0, length)) - a).normalized()
		var before := (a - curve.sample_baked(maxf(0.0, d - 4.0))).normalized()
		var bend := before.signed_angle_to(dir, Vector3.UP)
		if absf(bend) > 0.035:   # outside of corners only
			var out := dir.cross(Vector3.UP) * signf(bend)
			spots.append(Transform3D(Basis.looking_at(dir), a + out * (WIDTH * 0.5 + 5.0) + Vector3.UP * 0.42))
	mm.instance_count = spots.size()
	var shape := BoxShape3D.new()
	shape.size = box.size
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
		_body(shape, &"tarmac", spots[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = Materials.surface("concrete", "ground", {"tile": 1.5})
	add_child(inst)
