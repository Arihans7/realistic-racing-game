class_name OcclusionCulling
extends RefCounted
## Simple solids that tell the engine what cannot be seen: the hills, and the tunnel's walls and roof.

static func solid(points: PackedVector3Array, index: PackedInt32Array) -> OccluderInstance3D:
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(points, index)
	var o := OccluderInstance3D.new()
	o.occluder = shape
	return o

## The hills as a coarse solid the engine uses to skip what lies behind them. Always below the real ground.
static func hills(land: TerrainBuilder) -> OccluderInstance3D:
	const G := 32.0
	var n := int(minf((TerrainBuilder.N - 1) * TerrainBuilder.CELL, 4096.0) / G)
	var points := PackedVector3Array()
	var index := PackedInt32Array()
	for z in n + 1:
		for x in n + 1:
			var p := Vector3(TerrainBuilder.ORIGIN.x + x * G, 1e9, TerrainBuilder.ORIGIN.y + z * G)
			for dz in range(-1, 2):
				for dx in range(-1, 2): p.y = minf(p.y, land.height(p.x + dx * G * 0.5, p.z + dz * G * 0.5))
			for dz in [-1, 1]:
				for dx in [-1, 1]: p.y = minf(p.y, land.height(p.x + dx * G, p.z + dz * G))
			p.y -= 2.0
			points.append(p)
	for z in n:
		for x in n:
			var i := z * (n + 1) + x
			if maxf(maxf(points[i].y, points[i + 1].y), maxf(points[i + n + 1].y, points[i + n + 2].y)) < 2.0: continue   # sea and beach hide nothing
			index.append_array([i, i + 1, i + n + 1, i + 1, i + n + 2, i + n + 1])
	return solid(points, index)
