class_name Surfaces
extends RefCounted
## What each kind of ground does to a tyre.
## mu: grip against dry tarmac. peak_k / peak_a: slip ratio and tan(slip angle) where grip peaks.
## shape: how sharply grip falls past the peak. rolling: rolling resistance. drag: drag that grows with speed (N per m/s per wheel).
## rough: height of the bumps in metres. cool: how fast it takes heat out of the tread.

const TABLE := {
	&"tarmac": {"mu": 1.0, "peak_k": 0.11, "peak_a": 0.14, "shape": 1.42, "rolling": 0.012, "drag": 0.0, "rough": 0.0, "loose": false, "cool": 1.0},
	&"wet": {"mu": 0.70, "peak_k": 0.11, "peak_a": 0.13, "shape": 1.38, "rolling": 0.014, "drag": 0.5, "rough": 0.0, "loose": false, "cool": 4.0},
	&"dusty": {"mu": 0.88, "peak_k": 0.13, "peak_a": 0.16, "shape": 1.36, "rolling": 0.013, "drag": 0.0, "rough": 0.0, "loose": false, "cool": 1.0},
	&"gravel": {"mu": 0.62, "peak_k": 0.24, "peak_a": 0.28, "shape": 1.12, "rolling": 0.030, "drag": 2.0, "rough": 0.012, "loose": true, "cool": 1.0},
	&"sand": {"mu": 0.55, "peak_k": 0.30, "peak_a": 0.34, "shape": 1.08, "rolling": 0.090, "drag": 12.0, "rough": 0.010, "loose": true, "cool": 1.0},
	&"grass": {"mu": 0.50, "peak_k": 0.20, "peak_a": 0.24, "shape": 1.18, "rolling": 0.050, "drag": 5.0, "rough": 0.018, "loose": true, "cool": 1.2},
	&"mud": {"mu": 0.40, "peak_k": 0.30, "peak_a": 0.32, "shape": 1.08, "rolling": 0.080, "drag": 14.0, "rough": 0.020, "loose": true, "cool": 2.0},
}

## What rain makes of each kind of ground; wet sand packs firm, everything else gets slippery.
const IN_RAIN := {&"gravel": {"mu": 0.58}, &"sand": {"mu": 0.58, "rolling": 0.060}, &"grass": {"mu": 0.38, "cool": 2.0}, &"mud": {"mu": 0.33, "drag": 17.0}}

static var _wet := 0.0
static var _dust := 0.0
static var _now := {}                          # the table as the weather leaves it, in the open
static var _roof := PackedVector3Array()       # points along a tunnel, where it stays dry
static var _roof_box := AABB()

static func get_surface(id: StringName) -> Dictionary:
	return TABLE.get(id, TABLE[&"tarmac"])

## wet, dust: 0 to 1. roof: points along the middle of a tunnel, at most 30 m apart.
static func set_weather(wet: float, dust: float, roof: PackedVector3Array) -> void:
	_wet = wet
	_dust = dust
	if roof != _roof:
		_roof = roof
		_roof_box = AABB(roof[0], Vector3.ZERO) if roof.size() > 0 else AABB()
		for p in roof: _roof_box = _roof_box.expand(p)
		_roof_box = _roof_box.grow(9.0)
	_now = {}
	for id in TABLE:
		var row: Dictionary = TABLE[id]
		var rainy: Dictionary = row.merged(IN_RAIN[id], true) if IN_RAIN.has(id) else (TABLE[&"wet"] if id in [&"tarmac", &"dusty"] else row)
		_now[id] = _between(_between(row, TABLE[&"dusty"], dust) if id == &"tarmac" else row, rainy, wet)

static func _between(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	if k <= 0.0: return a
	if k >= 1.0: return b
	var out := a.duplicate()
	for key in a:
		if a[key] is float: out[key] = lerpf(a[key], b[key], k)
	return out

static func sheltered(at: Vector3) -> bool:
	if _roof.size() < 2 or not _roof_box.has_point(at): return false
	for i in _roof.size() - 1:
		var near := Geometry3D.get_closest_point_to_segment(at, _roof[i], _roof[i + 1])
		if absf(near.y - at.y) < 7.0 and Vector2(near.x - at.x, near.z - at.z).length_squared() < 64.0:
			var way := _roof[i + 1] - _roof[i]
			var along := (at - _roof[i]).dot(way) / way.length_squared()
			return (i > 0 or along >= 0.0) and (i < _roof.size() - 2 or along <= 1.0)
	return false

## Grip of the open road in this weather, 1 when dry.
static func weather_grip() -> float:
	return _now[&"tarmac"].mu if _now.has(&"tarmac") else 1.0

## What the tyre finds there in this weather, by name ...
static func under(id: StringName, at: Vector3) -> StringName:
	if id != &"tarmac" or maxf(_wet, _dust) < 0.4 or sheltered(at): return id
	return &"wet" if _wet >= 0.4 else &"dusty"

## ... and in numbers.
static func grip(id: StringName, at: Vector3) -> Dictionary:
	return get_surface(id) if (_wet <= 0.0 and _dust <= 0.0) or sheltered(at) else _now.get(id, _now[&"tarmac"])
