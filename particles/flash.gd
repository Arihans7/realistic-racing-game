class_name Flash
extends Node3D
## One lick of exhaust flame with its own short light.

var _left := 0.0
var _light: OmniLight3D
var _flame: MeshInstance3D
var _car: Node3D
var _pipe := Transform3D.IDENTITY

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # it follows the drawn car by itself
	process_priority = 1
	var quad := QuadMesh.new()
	quad.size = Vector2(0.24, 0.62)
	quad.center_offset = Vector3(0, 0.31, 0)
	var m := ShaderMaterial.new()
	m.shader = load("res://particles/flash.gdshader")
	quad.material = m
	_flame = MeshInstance3D.new()
	_flame.mesh = quad
	_flame.rotation.x = PI / 2        # points out of the tail
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flame)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.22)
	_light.omni_range = 3.5
	_light.position.z = 0.4
	add_child(_light)
	visible = false

## pipe: the exhaust's place on the car; the flame stays there while it burns.
func fire(size: float, car: Node3D, pipe: Vector3) -> void:
	_car = car
	_pipe.origin = pipe
	_follow()
	_left = 0.075
	visible = true
	_flame.scale = Vector3.ONE * size * randf_range(0.8, 1.2)
	(_flame.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("seed", randf())
	_light.light_energy = 3.0 * size

func _process(dt: float) -> void:
	if visible:
		_left -= dt
		if _left <= 0.0: visible = false
		else: _follow()

func _follow() -> void:
	global_transform = _car.get_global_transform_interpolated() * _pipe
