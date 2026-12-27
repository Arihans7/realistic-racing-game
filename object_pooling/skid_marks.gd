class_name SkidMarks
extends MultiMeshInstance3D
## Rubber on tarmac and ruts in soft ground: one ring of short pieces in a single draw. The newest replaces the oldest.

const MOST := 2400
const GAP := 0.3        # metres between points
const JUMP := 3.0       # further apart than this is not one mark
var laid := 0
var _last := {}
var _spots := {}        # tyre number: its patch from spinning on the spot

func _init() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	mm.mesh = plane
	mm.instance_count = MOST
	mm.visible_instance_count = 0
	multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load("res://object_pooling/skid_marks.gdshader")
	m.set_shader_parameter("noise_tex", Materials.noise())
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-4000, -100, -4000), Vector3(8000, 600, 8000))
	add_to_group(&"skid_marks")

func count() -> int:
	return mini(laid, MOST)

## Tyre number `key` slides over `at`. strength 0 to 1; loose: a rut instead of rubber.
func lay(key: int, at: Vector3, normal: Vector3, width: float, strength: float, loose: bool) -> void:
	if not _last.has(key):
		_last[key] = [at, strength]
		return
	var from: Vector3 = _last[key][0]
	var way := at - from
	var far := way.length()
	if far < GAP:
		return
	var before: float = _last[key][1]
	_last[key] = [at, strength]
	if far > JUMP:
		return
	var i := laid % MOST
	multimesh.set_instance_transform(i, piece(from, at, normal, width))
	multimesh.set_instance_custom_data(i, Color(before, strength, 1.0 if loose else 0.0, randf()))
	laid += 1
	multimesh.visible_instance_count = count()

## Tyre number `key` spins on the spot, `ahead` is where it points: one patch that turns blacker.
func burn(key: int, at: Vector3, ahead: Vector3, normal: Vector3, width: float, strength: float) -> void:
	var spot: Array = _spots.get(key, [-1, Vector3.INF, 0.0])
	if spot[0] < 0 or laid - spot[0] >= MOST or at.distance_to(spot[1]) > GAP * 0.8:
		spot = [laid, at, 0.0]
		laid += 1
		multimesh.set_instance_transform(spot[0] % MOST, piece(at - ahead * 0.3, at + ahead * 0.3, normal, width))
		multimesh.visible_instance_count = count()
	spot[2] = maxf(spot[2], strength)
	_spots[key] = spot
	multimesh.set_instance_custom_data(spot[0] % MOST, Color(spot[2], spot[2], 0.0, 0.5))

static func piece(from: Vector3, at: Vector3, normal: Vector3, width: float) -> Transform3D:
	var way := at - from
	var x := normal.cross(way).normalized()
	return Transform3D(Basis(x * width, normal, way * (1.0 + 0.02 / way.length())), (at + from) * 0.5 + normal * 0.012)

## The tyre grips again or leaves the ground.
func lift(key: int) -> void:
	_last.erase(key)
