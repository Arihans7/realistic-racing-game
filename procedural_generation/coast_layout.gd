class_name CoastLayout
extends RefCounted
## The Coast lap as numbers: road points, coastline, tunnel and beach. The sea is to the west (-X).

const SEED := 20261227
const HALF_WIDTH := 6.0
const VERGE := 9.0          # the road strip reaches this far from the centre
const TUNNEL := Vector2(1545, 1895)   # metres round the lap
const BEACH := Vector2(0, 560)
const MAX_CAMBER := 0.05
## x, z, height of the road, in driving order
const ROAD: Array[Vector3] = [
	Vector3(0, 0, 4.5), Vector3(0, -437, 5), Vector3(42, -800, 14), Vector3(-75, -1120, 27), Vector3(-48, -1420, 39),
	Vector3(-160, -1690, 45), Vector3(-78, -2050, 43), Vector3(60, -2330, 42), Vector3(270, -2430, 46), Vector3(395, -2310, 53),
	Vector3(385, -2130, 62), Vector3(520, -1960, 70), Vector3(500, -1770, 75), Vector3(372, -1640, 78), Vector3(450, -1430, 80), Vector3(645, -1250, 75),
	Vector3(610, -950, 62), Vector3(415, -765, 48), Vector3(480, -500, 33), Vector3(530, -230, 19), Vector3(405, 30, 9),
	Vector3(205, 160, 5.5), Vector3(48, 125, 4.5)]
## x, z of the shore, going round the island with the land on the right
const SHORE: Array[Vector2] = [
	Vector2(250, 520), Vector2(40, 470), Vector2(-70, 330), Vector2(-92, 0), Vector2(-88, -430), Vector2(-55, -690), Vector2(-55, -850),
	Vector2(-140, -1000), Vector2(-135, -1130), Vector2(-108, -1430), Vector2(-170, -1560), Vector2(-345, -1640), Vector2(-360, -1760),
	Vector2(-200, -1890), Vector2(-138, -2070), Vector2(-10, -2370), Vector2(170, -2520), Vector2(360, -2560), Vector2(620, -2560),
	Vector2(950, -2760), Vector2(1500, -2830), Vector2(2050, -2450), Vector2(2320, -1650), Vector2(2200, -750), Vector2(1800, -50),
	Vector2(1250, 360), Vector2(760, 440)]

var curve := Curve3D.new()
var _bank := PackedFloat32Array()
var _brake := PackedFloat32Array()
const BANK_STEP := 5.0

func _init() -> void:
	curve.bake_interval = 1.0
	var n := ROAD.size()
	for i in n + 1:
		var p := _at(i)
		var before := _at(i - 1)
		var after := _at(i + 1)
		var dir := (after - before).normalized()
		curve.add_point(p, -dir * p.distance_to(before) / 3.0, dir * p.distance_to(after) / 3.0)
	_camber()
	_braking()

func _at(i: int) -> Vector3:
	var p := ROAD[posmod(i, ROAD.size())]
	return Vector3(p.x, p.z, p.y)

func length() -> float:
	return curve.get_baked_length()

## Curvature in 1/m; + bends to the right.
func bend(offset: float, step := 8.0) -> float:
	var full := length()
	var a := curve.sample_baked(fposmod(offset - step, full), true)
	var b := curve.sample_baked(fposmod(offset, full), true)
	var c := curve.sample_baked(fposmod(offset + step, full), true)
	var u := Vector2(b.x - a.x, b.z - a.z)
	var v := Vector2(c.x - b.x, c.z - b.z)
	return u.angle_to(v) / maxf(u.length(), 0.01)

func _camber() -> void:
	var n := int(length() / BANK_STEP)
	var raw := PackedFloat32Array()
	for i in n: raw.append(clampf(bend(i * length() / n, 12.0) * 7.0, -MAX_CAMBER, MAX_CAMBER))
	for i in n:   # averaged over 60 m, so the road twists gently
		var sum := 0.0
		for k in range(-6, 7): sum += raw[posmod(i + k, n)]
		_bank.append(atan(sum / 13.0))

func bank(offset: float) -> float:
	var n := _bank.size()
	var f := fposmod(offset, length()) / length() * n
	var i := int(f)
	return lerpf(_bank[i % n], _bank[(i + 1) % n], f - i)

## Where a fast car has to brake: the speed each bend allows, carried backwards at braking pace.
func _braking() -> void:
	var n := int(length() / BANK_STEP)
	var allowed := PackedFloat32Array()
	for i in n: allowed.append(minf(sqrt(13.0 / maxf(absf(bend(i * length() / n, 12.0)), 0.0001)), 58.0))   # 58 m/s: gentler bends need no hard braking
	var speed := allowed.duplicate()
	for i in range(n * 2 - 1, -1, -1):
		speed[i % n] = minf(speed[i % n], sqrt(speed[(i + 1) % n] ** 2 + 2.0 * 10.0 * BANK_STEP))
	var hard := PackedFloat32Array()
	for i in n: hard.append(clampf((speed[i] ** 2 - speed[(i + 1) % n] ** 2) / (2.0 * BANK_STEP) / 10.0, 0.0, 1.0))
	for i in n:
		var sum := 0.0
		for k in range(-2, 3): sum += hard[posmod(i + k, n)]
		_brake.append(sum / 5.0)

## 0 to 1: how hard a fast car brakes here.
func braking(offset: float) -> float:
	return _brake[int(fposmod(offset, length()) / length() * _brake.size()) % _brake.size()]

static func within(offset: float, part: Vector2) -> bool:
	return offset >= part.x and offset <= part.y
