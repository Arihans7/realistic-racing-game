class_name DrawCallBatching
extends RefCounted
## Many copies of one mesh in a single draw: plants, rocks, posts, signs, lamps.

static func many(mesh: Mesh, spots: Array[Transform3D], material: Material = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size(): mm.set_instance_transform(i, spots[i])
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	if material: m.material_override = material
	return m
