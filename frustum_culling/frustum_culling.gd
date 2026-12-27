class_name FrustumCulling
extends RefCounted
## The engine skips whatever is outside the picture, but only whole objects: so the world is cut into squares.

## Sorts places into squares of `size` metres; with `kinds` above 1 also by looks, which take turns.
## Keys are (square x, square z, look), values lists of places.
static func cells(spots: Array, size: float, kinds := 1) -> Dictionary:
	var out := {}
	for i in spots.size():
		var x: Transform3D = spots[i]
		var c := Vector3i(floori(x.origin.x / size), floori(x.origin.z / size), i % kinds)
		if not out.has(c): out[c] = [] as Array[Transform3D]
		out[c].append(x)
	return out
