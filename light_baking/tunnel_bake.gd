class_name TunnelBake
extends RefCounted
## Light on the tunnel's walls and road, worked out once while loading and stored in the mesh.

const BOUNCE := 0.16
const DAY := Color(0.62, 0.62, 0.66)

## Light on a surface point. mouth: metres to the nearest opening.
static func light(at: Vector3, normal: Vector3, lamps: Array[Vector3], tint: Color, mouth: float) -> Color:
	var sum := 0.0
	for l in lamps:
		var v := l - at
		var d2 := v.length_squared()
		if d2 > 1600.0: continue
		sum += (maxf(normal.dot(v) / sqrt(d2), 0.0) + BOUNCE) * 11.0 / (d2 + 6.0)
	var day := 1.5 * exp(-mouth / 11.0)
	return Color(tint.r * sum + DAY.r * day, tint.g * sum + DAY.g * day, tint.b * sum + DAY.b * day)
