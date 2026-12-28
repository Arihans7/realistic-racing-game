class_name CarVisual
extends Node3D
## Stand-in body for cars without a detailed model yet (see car_model.gd), shaped from the car's real dimensions.

# side profiles, nose to tail: position 0..1, belt height, roof height (as part of car height), width
const SHAPES := {
	&"gt": [[0.0, .34, .34, .74], [.03, .52, .52, .90], [.14, .60, .60, .98], [.34, .66, .68, 1.0], [.46, .69, .96, .99], [.58, .70, 1.0, .99], [.74, .71, .90, 1.0], [.88, .72, .76, .99], [.97, .70, .70, .94], [1.0, .52, .52, .86]],
	&"rally": [[0.0, .36, .36, .76], [.03, .54, .54, .92], [.16, .62, .62, 1.0], [.29, .67, .70, 1.0], [.42, .69, .98, .98], [.60, .70, 1.0, .98], [.84, .71, .95, .99], [.96, .70, .76, .97], [1.0, .50, .50, .88]],
	&"offroad": [[0.0, .40, .40, .84], [.03, .60, .60, .95], [.24, .65, .65, 1.0], [.31, .66, .70, 1.0], [.38, .67, .98, .98], [.60, .67, 1.0, .98], [.93, .67, .98, .98], [.98, .66, .80, .97], [1.0, .42, .42, .94]],
}
const PAINT := {&"gt": Color(0.03, 0.07, 0.22), &"rally": Color(0.75, 0.76, 0.78), &"offroad": Color(0.13, 0.17, 0.10)}

var car: Car
var _wheels: Array[Node3D] = []
var _spin: Array[Node3D] = []
var _tail: StandardMaterial3D

func _ready() -> void:
	car = get_parent()
	if car.spec.bike: _bike_body()
	else:
		_body()
		_lights()
	for i in car.wheels.size(): _wheel(i)

func _mat(color: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m

func _body() -> void:
	var s := car.spec
	var paint := _mat(PAINT[s.id], 0.32, 0.55)
	paint.clearcoat_enabled = true
	paint.clearcoat = 1.0
	paint.clearcoat_roughness = 0.04
	var glass := _mat(Color(0.015, 0.018, 0.02), 0.04, 0.0)
	glass.metallic_specular = 0.9
	var trim := _mat(Color(0.02, 0.02, 0.022), 0.7)
	_loft(paint, 0); _loft(glass, 1); _loft(paint, 2); _loft(trim, 3)

## part 0: lower body and bonnet, 1: windows, 2: roof, 3: underside
func _loft(material: Material, part: int) -> void:
	var s := car.spec
	var shape: Array = SHAPES[s.id]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	var steps := 160 if part == 0 else 48
	for i in steps + 1:
		var t := i / float(steps)
		var k := 1
		while k < shape.size() - 1 and shape[k][0] < t: k += 1
		var a: Array = shape[k - 1]
		var b: Array = shape[k]
		var before: Array = shape[maxi(k - 2, 0)]
		var after: Array = shape[mini(k + 1, shape.size() - 1)]
		var f: float = clampf((t - a[0]) / (b[0] - a[0]), 0, 1)
		var v: Array[float] = []
		for c in [1, 2, 3]: v.append(minf(cubic_interpolate(a[c], b[c], before[c], after[c], f), 1.02))
		var z := (t - 0.5) * s.size.z
		var low := s.ground_clearance - s.cg_height
		var belt := v[0] * s.size.y - s.cg_height
		var roof := maxf(v[1], v[0]) * s.size.y - s.cg_height
		var w := v[2] * s.size.x * 0.5
		var cabin := clampf((v[1] - v[0]) / 0.2, 0.0, 1.0)
		var ring := PackedVector3Array()
		var side_low := lerpf(low, belt, 0.35)
		match part:
			0:
				for q in 21:
					var up := q / 20.0
					var x := w * (1.0 - 0.10 * pow(1.0 - up, 3.0) - 0.12 * pow(up, 5.0))
					var y := lerpf(low, belt, up)
					for wheel in car.wheels:   # wheel arches
						if Vector2(z - wheel.local.z, y - wheel.local.y).length() < s.wheel_radius * 1.13:
							x = minf(x, s.track * 0.5 - s.wheel_width * 0.75)
					ring.append(Vector3(x, y, z))
				ring.append(Vector3(w * .5, belt + .03 * s.size.y, z))
				ring.append(Vector3(0.0, belt + .04 * s.size.y, z))
			1:
				for p in [[w * .87, belt - .01], [lerpf(w * .87, w * .74, cabin), lerpf(belt, roof, .55)], [lerpf(w * .87, w * .66, cabin), lerpf(belt, roof, .90)], [w * .55, lerpf(belt, roof, .985)], [0.0, roof - .004]]: ring.append(Vector3(p[0], p[1], z))
			2:
				for p in [[w * .665, lerpf(belt, roof, .89)], [w * .56, lerpf(belt, roof, .99) + .006], [w * .3, roof + .012], [0.0, roof + .015]]: ring.append(Vector3(p[0], p[1], z))
			3:
				for p in [[w * .9, low], [0.0, low]]: ring.append(Vector3(p[0], p[1], z))
		var full := ring.duplicate()
		for j in range(ring.size() - 2, -1, -1): full.append(ring[j] * Vector3(-1, 1, 1))
		if part == 2 and cabin < 0.93: full = PackedVector3Array()
		if part == 1 and cabin < 0.02: full = PackedVector3Array()
		rings.append(full)
	for i in steps:
		var a := rings[i]
		var b := rings[i + 1]
		if a.is_empty() or b.is_empty(): continue
		for j in a.size() - 1:
			var quad := [a[j], b[j], a[j + 1], a[j + 1], b[j], b[j + 1]]
			if part == 3: quad = [a[j], a[j + 1], b[j], a[j + 1], b[j + 1], b[j]]
			for v in quad: st.add_vertex(v)
	if part == 0:
		for end in [0, steps]:
			var r := rings[end]
			for j in range(1, r.size() - 1):
				var tri := [r[0], r[j], r[j + 1]] if end == 0 else [r[0], r[j + 1], r[j]]
				for v in tri: st.add_vertex(v)
	st.index()
	st.generate_normals()
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = material
	add_child(m)

func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = at
	m.material_override = material
	add_child(m)

## A motorbike and its rider in simple shapes.
func _bike_body() -> void:
	var y := -car.spec.cg_height
	var paint := _mat(Color(0.05, 0.10, 0.35) if car.spec.id == &"s1000rr" else Color(0.03, 0.03, 0.035), 0.3, 0.5)
	var dark := _mat(Color(0.02, 0.02, 0.022), 0.6)
	_tail = _mat(Color(0.35, 0.0, 0.0), 0.2)
	_tail.emission_enabled = true
	_tail.emission = Color(1.0, 0.04, 0.02)
	for part in [[Vector3(0.36, 0.36, 0.62), Vector3(0, y + 0.72, -0.42), paint], [Vector3(0.30, 0.22, 0.44), Vector3(0, y + 0.90, -0.06), paint], [Vector3(0.24, 0.10, 0.62), Vector3(0, y + 0.80, 0.42), dark],
			[Vector3(0.30, 0.34, 0.44), Vector3(0, y + 0.42, -0.02), dark], [Vector3(0.70, 0.04, 0.04), Vector3(0, y + 0.88, -0.36), dark], [Vector3(0.10, 0.08, 0.56), Vector3(0, y + 0.40, 0.44), dark], [Vector3(0.18, 0.05, 0.03), Vector3(0, y + 0.86, 0.74), _tail],
			[Vector3(0.34, 0.56, 0.24), Vector3(0, y + 1.14, 0.10), paint], [Vector3(0.24, 0.26, 0.30), Vector3(0, y + 1.52, -0.06), dark]]:
		_box(part[0], part[1], part[2])

func _lights() -> void:
	var s := car.spec
	var head := _mat(Color(0.9, 0.95, 1.0), 0.1)
	head.emission_enabled = true
	head.emission = Color(0.9, 0.95, 1.0)
	head.emission_energy_multiplier = 1.5
	_tail = _mat(Color(0.35, 0.0, 0.0), 0.2)
	_tail.emission_enabled = true
	_tail.emission = Color(1.0, 0.04, 0.02)
	var y: float = SHAPES[s.id][1][1] * s.size.y - s.cg_height
	for side in [-1.0, 1.0]:
		_box(Vector3(0.36, 0.05, 0.10), Vector3(side * s.size.x * 0.33, y - 0.03, -s.size.z * 0.482), head)
		_box(Vector3(0.42, 0.05, 0.04), Vector3(side * s.size.x * 0.29, y + s.size.y * 0.09, s.size.z * 0.492), _tail)

func _wheel(i: int) -> void:
	var s := car.spec
	var radius := car.wheels[i].radius
	var pivot := Node3D.new()
	add_child(pivot)
	var spin := Node3D.new()
	pivot.add_child(spin)
	_wheels.append(pivot)
	_spin.append(spin)
	var out := -1.0 if i % 2 == 0 else 1.0
	var rubber := _mat(Color(0.018, 0.018, 0.019), 0.88)
	var alloy := _mat(Color(0.32, 0.33, 0.35), 0.28, 0.95)
	var dark := _mat(Color(0.02, 0.02, 0.02), 0.6, 0.4)
	var tire := TorusMesh.new()
	tire.outer_radius = radius
	tire.inner_radius = radius * 0.66
	tire.rings = 48
	var t := MeshInstance3D.new()
	t.mesh = tire
	t.rotation.z = PI / 2
	t.scale = Vector3(1, s.wheel_width / (s.wheel_radius * 0.34), 1)
	t.material_override = rubber
	spin.add_child(t)
	var hub := CylinderMesh.new()
	hub.top_radius = s.wheel_radius * 0.72
	hub.bottom_radius = hub.top_radius
	hub.height = s.wheel_width * 0.7
	var h := MeshInstance3D.new()
	h.mesh = hub
	h.rotation.z = PI / 2
	h.material_override = dark
	spin.add_child(h)
	for k in 5:
		for d in [-0.11, 0.11]:
			var spoke := BoxMesh.new()
			spoke.size = Vector3(0.035, s.wheel_radius * 0.68, 0.035)
			var m := MeshInstance3D.new()
			m.mesh = spoke
			m.material_override = alloy
			var a: float = k / 5.0 * TAU + d
			m.transform = Transform3D(Basis(Vector3.RIGHT, a), Vector3(out * s.wheel_width * 0.40, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, s.wheel_radius * 0.35, 0))
			spin.add_child(m)

func _process(_dt: float) -> void:
	for i in car.wheels.size():
		var w := car.wheels[i]
		_wheels[i].position = w.local + Vector3.UP * w.compression
		_wheels[i].rotation.y = -w.steer
		_spin[i].rotation.x = -w.angle
	_tail.emission_energy_multiplier = 7.0 if (car.brake if car.powertrain.gear > 0 else car.throttle) > 0.05 else 0.6
