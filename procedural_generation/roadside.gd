class_name Roadside
extends Node3D
## Reflector posts and plain arrow boards in the bends; both fall when hit.

const POST_GAP := 40.0
const SHARP := 1.0 / 130.0     # bends tighter than this get arrow boards
var posts: Array[Transform3D] = []
var signs: Array[Transform3D] = []
var _on_right: Array[bool] = []   # which side of the road each board stands on
var _down := {}
var _body: MultiMesh
var _poles: MultiMesh
var _boards := {}                 # sign number -> [its batch, its place in it]
const POLE := Transform3D(Basis.IDENTITY, Vector3(0, 0.75, -0.04))
const BOARD := Transform3D(Basis.IDENTITY, Vector3(0, 1.32, 0))

func plan(layout: CoastLayout) -> void:
	var full := layout.length()
	var clear := CoastLayout.TUNNEL + Vector2(-14, 14)
	for i in int(full / POST_GAP):
		var d := i * POST_GAP
		if CoastLayout.within(d, clear): continue
		for s in [-1.0, 1.0]:
			if s < 0 and CoastLayout.within(d, RoadBuilder.RAIL): continue   # the guard rail is there
			posts.append(_spot(layout, d, s * 7.35, -0.1))
	for i in int(full / 14.0):
		var d := i * 14.0
		var bend := layout.bend(d, 12.0)
		if CoastLayout.within(d, clear) or absf(bend) < SHARP: continue
		signs.append(_spot(layout, d, -signf(bend) * 8.6, -0.4))
		_on_right.append(bend < 0.0)

func _spot(layout: CoastLayout, d: float, x: float, y: float) -> Transform3D:
	var at := layout.curve.sample_baked(d, true)
	var dir := layout.curve.sample_baked(fposmod(d + 1.0, layout.length()), true) - at
	var level := Basis.looking_at(Vector3(dir.x, 0, dir.z), Vector3.UP)
	return Transform3D(level, at + level.x * x + Vector3(0, y - sin(layout.bank(d)) * x, 0))

func build() -> void:
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.72, 0.71, 0.68)
	white.roughness = 0.55
	var post := BoxMesh.new()
	post.size = Vector3(0.11, 1.0, 0.045)
	post.material = white
	var band := BoxMesh.new()
	band.size = Vector3(0.114, 0.17, 0.05)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.03, 0.035)
	dark.roughness = 0.5
	band.material = dark
	var eye := BoxMesh.new()
	eye.size = Vector3(0.05, 0.1, 0.056)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.95, 0.42, 0.08)
	glass.metallic = 0.6
	glass.roughness = 0.15
	eye.material = glass
	var whole := ArrayMesh.new()   # one mesh, three materials, so a fallen post moves as one
	for part in [[post, 0.5], [band, 0.80], [eye, 0.80]]:
		var st := SurfaceTool.new()
		st.append_from(part[0], 0, Transform3D(Basis.IDENTITY, Vector3(0, part[1], 0)))
		st.set_material(part[0].material)
		st.commit(whole)
	var m := DrawCallBatching.many(whole, posts)
	_body = m.multimesh
	add_child(m)
	var board := BoxMesh.new()
	board.size = Vector3(0.62, 0.62, 0.02)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.5, 0.51, 0.52)
	steel.metallic = 0.8
	steel.roughness = 0.45
	var pole := CylinderMesh.new()
	pole.top_radius = 0.03
	pole.bottom_radius = 0.03
	pole.height = 1.5
	pole.radial_segments = 8
	pole.material = steel
	var poles: Array[Transform3D] = []
	var right: Array[Transform3D] = []
	var left: Array[Transform3D] = []
	for i in signs.size():
		poles.append(signs[i] * POLE)
		var way := left if _on_right[i] else right
		_boards[i] = [way, way.size()]
		way.append(signs[i] * BOARD)
	var stand := DrawCallBatching.many(pole, poles)
	_poles = stand.multimesh
	add_child(stand)
	for way in [[left, -1.0], [right, 1.0]]:
		if way[0].is_empty(): continue
		var mat := ShaderMaterial.new()
		mat.shader = load("res://procedural_generation/arrow_board.gdshader")
		mat.set_shader_parameter("way", way[1])
		var batch := DrawCallBatching.many(board, way[0], mat)
		add_child(batch)
		for i in _boards:
			if is_same(_boards[i][0], way[0]): _boards[i][0] = batch.multimesh

## Lays down the posts and signs under a car of this size; returns how many fell.
func knock(car: Transform3D, size: Vector3) -> int:
	const FLAT := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0.1205, -0.9927), Vector3(0, 0.9927, 0.1205)), Vector3(0, 0.1, 0))
	var fell := 0
	var from := car.affine_inverse()
	for i in posts.size() + signs.size():
		var x := posts[i] if i < posts.size() else signs[i - posts.size()]
		if absf(x.origin.x - car.origin.x) > 4.0 or absf(x.origin.z - car.origin.z) > 4.0 or _down.has(i): continue
		var at := from * x.origin
		if absf(at.x) > size.x * 0.5 + 0.1 or absf(at.z) > size.z * 0.5 + 0.2 or absf(at.y) > 2.0: continue
		_down[i] = true
		fell += 1
		if i < posts.size():
			if _body: _body.set_instance_transform(i, x * FLAT)
		elif _poles:
			var k := i - posts.size()
			_poles.set_instance_transform(k, x * FLAT * POLE)
			_boards[k][0].set_instance_transform(_boards[k][1], x * FLAT * BOARD)
	return fell
