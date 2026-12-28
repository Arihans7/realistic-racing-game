class_name Flash
extends Node3D
## One burst of fire out of one exhaust pipe, with its own flickering light (see flash.gdshader).

const LIFE := 0.34
var age := LIFE
var held := false            # stands still for pictures
var _power := 1.0
var _light: OmniLight3D
var _flame: MeshInstance3D
var _mat := ShaderMaterial.new()
var _car: Node3D
var _pipe := Transform3D.IDENTITY
var _flicker := 0.0
static var _noise: NoiseTexture3D

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # it follows the drawn car by itself
	process_priority = 1
	var box := BoxMesh.new()
	box.size = Vector3(0.68, 0.68, 1.0)       # WIDE in the shader
	_mat.shader = load("res://particles/flash.gdshader")
	_mat.set_shader_parameter(&"noise_tex", noise())
	_flame = MeshInstance3D.new()
	# the box begins at the pipe
	var shifted := SurfaceTool.new()
	shifted.append_from(box, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.5)))
	_flame.mesh = shifted.commit()
	_flame.material_override = _mat
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flame)
	_light = OmniLight3D.new()
	_light.omni_range = 4.0
	_light.omni_attenuation = 1.4
	_light.light_specular = 0.35
	add_child(_light)
	visible = false

static func noise() -> NoiseTexture3D:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.035
		n.fractal_octaves = 4
		n.fractal_gain = 0.55
		_noise = NoiseTexture3D.new()
		_noise.width = 64
		_noise.height = 64
		_noise.depth = 64
		_noise.seamless = true
		_noise.noise = n
	return _noise

## pipe: the mouth on the car, its z axis the way the gas leaves. power: 0.3 a crackle .. 1 a bang. length: of the longest flame, metres
func fire(power: float, car: Node3D, pipe: Transform3D, radius: float, length: float) -> void:
	_car = car
	_pipe = pipe
	_power = clampf(power, 0.2, 1.0)
	age = 0.0
	_flame.scale = Vector3.ONE * length * randf_range(0.85, 1.15)
	_flicker = randf() * 10.0
	_mat.set_shader_parameter(&"seed", randf())
	_mat.set_shader_parameter(&"power", _power)
	_mat.set_shader_parameter(&"mouth", radius / _flame.scale.x)
	_mat.set_shader_parameter(&"blue", clampf(randf_range(0.1, 0.9) + (0.5 - _power) * 0.5, 0.0, 1.0))
	visible = true
	_follow()

func _process(dt: float) -> void:
	if not visible: return
	if not held: age += dt
	if age >= LIFE or not is_instance_valid(_car): visible = false
	else: _follow()

func _follow() -> void:
	global_transform = _car.get_global_transform_interpolated() * _pipe
	_mat.set_shader_parameter(&"age", age)
	_mat.set_shader_parameter(&"up", (global_basis.inverse() * Vector3.UP).normalized())
	var burning := minf(age / 0.012, 1.0) * exp(-maxf(age - 0.03, 0.0) / 0.045)
	_light.light_energy = 1.5 * _power * burning * (0.85 + 0.15 * sin(age * 190.0 + _flicker))
	_light.light_color = Color(1.0, 0.62, 0.32).lerp(Color(1.0, 0.36, 0.10), clampf(age / 0.14, 0.0, 1.0))
	_light.position.z = _flame.scale.z * (0.22 + 0.35 * minf(age / 0.07, 1.0))
	_light.visible = burning > 0.02
