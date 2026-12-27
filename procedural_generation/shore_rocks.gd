class_name ShoreRocks
extends Node3D
## Boulders in the surf, along the part of the shore the road looks down on.

const COAST := Vector2(560, 2560)    # metres round the lap where the sea is close below
var rocks: Array[Transform3D] = []

func plan(layout: CoastLayout, land: TerrainBuilder) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = CoastLayout.SEED + 77
	var d := COAST.x
	while d < COAST.y:
		var at := layout.curve.sample_baked(d, true)
		var dir := layout.curve.sample_baked(d + 1.0, true) - at
		var sea := Vector3(dir.z, 0, -dir.x).normalized()      # to the left of the road
		var foot := Vector3.INF
		for k in range(20, 330, 2):
			var p := at + sea * k
			if land.height(p.x, p.z) < 0.2:
				foot = Vector3(p.x, 0, p.z)
				break
		d += 14.0
		if foot == Vector3.INF: continue
		for n in 2:
			var p := foot + sea * rng.randf_range(-3.0, 16.0) + dir.normalized() * rng.randf_range(-7.0, 7.0)
			var size := lerpf(0.8, 3.6, pow(rng.randf(), 2.0))
			var ground := land.height(p.x, p.z)
			var yaw := rng.randf() * TAU
			if ground > 2.6 or ground < -5.0 or _near(layout, p): continue
			p.y = maxf(ground, -1.6) - 0.35 * size
			rocks.append(Transform3D((Basis(Vector3.RIGHT, rng.randf_range(-0.4, 0.4)) * Basis(Vector3.UP, yaw)).scaled(Vector3.ONE * size), p))

func _near(layout: CoastLayout, p: Vector3) -> bool:
	var q := layout.curve.get_closest_point(p)
	return Vector2(q.x - p.x, q.z - p.z).length() < 27.0

func build() -> void:
	var dark := {"plant": false, "tree": false, "reach": 2000.0, "tint": Color(0.50, 0.60, 0.72)}   # wet stone
	_lay("namaqualand_boulder_03", "surf", dark, rocks.filter(func(x): return int(x.origin.x) % 2 == 0))
	_lay("namaqualand_boulder_04", "surf", dark, rocks.filter(func(x): return int(x.origin.x) % 2 != 0))

func _lay(model: String, part: String, k: Dictionary, spots: Array) -> void:
	if spots.is_empty(): return
	var cells := FrustumCulling.cells(spots, 256.0)
	var mesh: Mesh = Scatter.meshes(model, k, part)[0]
	for c in cells: add_child(DrawCallBatching.many(mesh, cells[c]))
