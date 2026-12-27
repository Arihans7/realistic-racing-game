class_name WorldLight
extends Node3D
## Sky photo, matching sun and air. What they look like comes from the weather (weather/weather.gd).

const SHADOW_REACH := 260.0
var env := Environment.new()
var sun := DirectionalLight3D.new()
var cloud_material := ShaderMaterial.new()
var occlusion := AmbientOcclusion.new()
var air := AtmosphericScattering.new()
var blur := MotionBlur.new()
var exposure := 1.0          # what the eye is used to now
var exposure_target := 1.0
var shelter := 0.0           # 1 deep in a tunnel, where no rain or dust hangs in the air
var spread := SoftShadows.SPREAD
var sky_a: StringName        # the photo shown, the one it changes to, and how far that has come
var sky_b: StringName
var sky_t := 1.0
var _sky_next: StringName
var _sky_secs := 1.0
var _haze := 0.0
var _base_exposure := 1.0
var _cloud_time := 0.0
var _grade := {}             # the colours wanted, and those in the table now or being worked out
var _grade_done := {}
var _grade_task := -1
var _grade_out := {}
var compositor := Compositor.new()

## w: an entry of Weather.TABLE.
static func make(w: Dictionary) -> WorldLight:
	var l := WorldLight.new()
	l._build(w)
	return l

func _build(w: Dictionary) -> void:
	cloud_material.shader = load("res://volumetric_clouds/sky.gdshader")
	cloud_material.set_shader_parameter("cloud_noise", _cloud_noise())
	var sky := Sky.new()
	sky.sky_material = cloud_material
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.adjustment_enabled = true
	VolumetricLight.setup(env)
	var we := WorldEnvironment.new()
	we.environment = env
	compositor.compositor_effects = [occlusion, air, blur]
	we.compositor = compositor
	add_child(we)
	sun.name = "Sun"
	SoftShadows.setup(sun, SHADOW_REACH)
	add_child(sun)
	env.adjustment_color_correction = ColorGrade.make(w.grade)
	_grade_done = w.grade
	for id in Weather.IDS:
		if Weather.TABLE[id].sky == w.sky: show_sky(id, 0.0)
	show_weather(w)
	Components.register(&"ambient_occlusion", func(on): occlusion.enabled = on)
	Components.register(&"soft_shadows", func(on): sun.shadow_enabled = on)
	Components.register(&"hdri_sky", func(on): env.background_mode = Environment.BG_SKY if on else Environment.BG_COLOR)
	Components.register(&"motion_blur", func(on): blur.enabled = on)
	Components.register(&"color_grade", func(on): env.adjustment_enabled = on)
	Components.register(&"volumetric_clouds", func(on): cloud_material.set_shader_parameter("clouds", on))
	Components.register(&"atmospheric_scattering", func(on): air.enabled = on)
	Components.register(&"volumetric_light", func(on): env.volumetric_fog_enabled = on)

## Everything but the photo. Never touches what the player can switch off.
func show_weather(w: Dictionary) -> void:
	sun.visible = w.sun_energy > 0.01
	sun.light_energy = w.sun_energy
	sun.light_color = w.sun_color
	sun.basis = Basis.looking_at(-to_sun(w), Vector3.UP)
	spread = w.sun_spread
	sun.light_angular_distance = spread
	air.sun_dir = sun.basis.z
	air.thickness = w.air
	air.brightness = w.air_brightness
	air.warm = w.air_warm
	air.cool = w.air_cool
	air.haze_color = w.haze_color
	air.haze_glow = w.haze_glow
	_haze = w.haze
	air.haze = _haze * (1.0 - 0.85 * shelter)
	env.volumetric_fog_density = w.fog
	env.volumetric_fog_albedo = w.fog_color
	_base_exposure = w.exposure
	_grade = w.grade
	var h: Color = w.haze_color
	var c: Color = w.sky_cool
	var a: Color = w.sky_warm
	var set_to := {"sun_dir": sun.basis.z, "cover": w.cloud_cover, "sun_color": w.cloud_light, "cool": Vector3(c.r, c.g, c.b), "warm": Vector3(a.r, a.g, a.b),
		"murk": Vector4(h.r, h.g, h.b, w.haze), "murk_glow": w.haze_glow}
	_sky_waiting.merge(set_to, true)

## The way to the sun, with the photo turned so that it stands over the sea.
static func to_sun(w: Dictionary) -> Vector3:
	return w.sun_at.rotated(Vector3.UP, _turn(w))

static func _turn(w: Dictionary) -> float:
	return atan2(w.sun_at.z, w.sun_at.x) - atan2(Weather.OVER_SEA.y, Weather.OVER_SEA.x)

## Fades to another weather's photo. Two photos can be mixed at a time, so a third waits for the fade that is running.
func show_sky(id: StringName, secs: float) -> void:
	_sky_next = id
	_sky_secs = maxf(secs, 0.01)
	if secs <= 0.0:
		sky_a = id
		sky_b = id
		sky_t = 1.0
		_put_skies()

func sky_changing() -> bool:
	return sky_t < 1.0 or sky_b != _sky_next

func step_sky(dt: float) -> void:
	if sky_t >= 1.0 and sky_b != _sky_next:
		sky_a = sky_b
		sky_b = _sky_next
		sky_t = 0.0
	elif sky_a == _sky_next and sky_b != _sky_next:      # turning back
		sky_a = sky_b
		sky_b = _sky_next
		sky_t = 1.0 - sky_t
	sky_t = minf(sky_t + dt / _sky_secs, 1.0)
	_put_skies()

func _put_skies() -> void:
	var a: Dictionary = Weather.TABLE[sky_a]
	var b: Dictionary = Weather.TABLE[sky_b]
	if sky_t >= 1.0: a = b
	var set_to := {"panorama": load(a.sky), "turn": _turn(a), "energy": a.sky_energy, "panorama_b": load(b.sky), "turn_b": _turn(b), "energy_b": b.sky_energy,
		"blend": smoothstep(0.0, 1.0, sky_t) if sky_t < 1.0 else 0.0}
	_sky_waiting.merge(set_to, true)

const SKY_EVERY := 1.0 / 15.0      # seconds between two drawings while the weather changes
var sky_draws := 0
var _sky_waiting := {}             # what the sky shader has not been told yet
var _sky_age := 0.0

## Every new number makes the engine draw the sky's reflections anew, 3 to 6 ms each time, so they go over in bundles.
func _draw_sky() -> void:
	_sky_age = 0.0
	if _sky_waiting.is_empty(): return
	sky_draws += 1
	for k in _sky_waiting: cloud_material.set_shader_parameter(k, _sky_waiting[k])
	_sky_waiting.clear()

## Works the colour table out beside the game and puts it in when it is ready.
var _grade_worn: Image

func _regrade() -> void:
	if _grade_task >= 0:
		if not WorkerThreadPool.is_task_completed(_grade_task): return
		WorkerThreadPool.wait_for_task_completion(_grade_task)
		_grade_task = -1
		_wear(_grade_out.slices)
	if _grade == _grade_done: return
	_grade_done = _grade
	var out := {"p": _grade}
	_grade_out = out
	_grade_task = WorkerThreadPool.add_task(func(): out.slices = ColorGrade.slices(out.p))

func _wear(slices: Array[Image]) -> void:
	(env.adjustment_color_correction as ImageTexture3D).update(slices)
	_grade_worn = slices[slices.size() / 2]

## Puts sky and colours in at once, for a change that takes no time.
func settle() -> void:
	_draw_sky()
	if _grade_task >= 0: WorkerThreadPool.wait_for_task_completion(_grade_task)
	_grade_task = -1
	_grade_done = _grade
	_wear(ColorGrade.slices(_grade))

## The colour table on the screen: its middle slice.
func grade_shown() -> PackedByteArray:
	return _grade_worn.get_data()

func _exit_tree() -> void:
	if _grade_task >= 0: WorkerThreadPool.wait_for_task_completion(_grade_task)
	_grade_task = -1

static func _cloud_noise() -> ImageTexture3D:
	const N := 96
	var raw := TerrainBuilder.unpack("res://volumetric_clouds/noise.gz")
	var slices: Array[Image] = []
	for i in N: slices.append(Image.create_from_data(N, N, false, Image.FORMAT_RG8, raw.slice(i * N * N * 2, (i + 1) * N * N * 2)))
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RG8, N, N, N, false, slices)
	return t

## Eyes and cameras adapt at most 1.5 stops (x2.8) a second.
static func adapt(now: float, target: float, dt: float) -> float:
	return pow(2.0, move_toward(log(now) / log(2.0), log(target) / log(2.0), 1.5 * dt))

func _process(dt: float) -> void:
	exposure = adapt(exposure, exposure_target, minf(dt, 0.1))
	env.tonemap_exposure = _base_exposure * exposure
	air.haze = _haze * (1.0 - 0.85 * shelter)
	_regrade()
	_sky_age += dt
	if _sky_age >= SKY_EVERY: _draw_sky()
	_cloud_time = fmod(_cloud_time + dt, 20000.0)
	RenderingServer.global_shader_parameter_set(&"cloud_time", _cloud_time)

## Finds the brightest spot in the sky photo, so shadows fall the way the picture says they should.
static func sun_basis(tex: Texture2D) -> Basis:
	var dir := Vector3(0.5, 0.74, 0.45)
	var img := tex.get_image() if tex else null
	if img:
		if img.is_compressed(): img.decompress()
		img.resize(512, 256, Image.INTERPOLATE_BILINEAR)
		var best := -1.0
		var at := Vector2i.ZERO
		for y in 128:
			for x in 512:
				var l := img.get_pixel(x, y).get_luminance()
				if l > best:
					best = l
					at = Vector2i(x, y)
		# centre of the bright patch, finer than one pixel
		var sum := Vector2.ZERO
		var weight := 0.0
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var y := at.y + dy
				if y < 0 or y > 127: continue
				var l := img.get_pixel(posmod(at.x + dx, 512), y).get_luminance()
				if l > best * 0.4:
					sum += Vector2(at.x + dx + 0.5, y + 0.5) * l
					weight += l
		var c := sum / weight
		var u := c.x / 512.0 * TAU
		var v := c.y / 256.0 * PI
		dir = Vector3(sin(u) * sin(v), cos(v), -cos(u) * sin(v))
	return Basis.looking_at(-dir.normalized(), Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
