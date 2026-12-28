class_name CoastMap
extends Track
## The Coast: a 6 km sunset lap round the west side of an island.

const DIR := "res://assets/maps/coast/"
var layout := CoastLayout.new()
var terrain := TerrainBuilder.new()
var road := RoadBuilder.new()
var ocean := Ocean.new()
var scatter := Scatter.new()
var roadside := Roadside.new()
var shore := ShoreRocks.new()
var ambience := Ambience.new()
var _tick := 0

func _ready() -> void:
	var t := Time.get_ticks_msec()
	curve = layout.curve
	half_width = CoastLayout.HALF_WIDTH
	spawn = road_transform(60.0)
	first_weather = &"sunset"
	light = WorldLight.make(Weather.TABLE[first_weather])
	add_child(light)
	add_child(terrain)
	terrain.build(DIR, curve)
	ocean.setup(terrain.material)
	add_child(ocean)
	Components.register(&"wave_shader", func(on): ocean.visible = on)
	add_child(road)
	road.build(self, layout, DIR)
	Components.register(&"light_baking", road.set_baked)
	roadside.plan(layout)
	add_child(roadside)
	roadside.build()
	print("coast: land, sea and road ready after %d ms" % (Time.get_ticks_msec() - t))
	add_child(ambience)
	shore.plan(layout, terrain)
	add_child(shore)
	shore.build()
	add_child(OcclusionCulling.hills(terrain))
	scatter.plan(layout, terrain)
	print("coast: planted after %d ms" % (Time.get_ticks_msec() - t))
	add_child(scatter)
	scatter.build()
	print("coast: ready after %d ms" % (Time.get_ticks_msec() - t))
	traffic = Traffic.new(self)
	add_child(traffic)
	Components.register(&"procedural_generation", func(on):
		scatter.visible = on
		shore.visible = on)
	Components.register(&"occlusion_culling", func(on): get_viewport().use_occlusion_culling = on)
	Components.register(&"subsurface_scattering", scatter.set_glow)
	Components.register(&"billboard_imposters", func(on): for m in get_tree().get_nodes_in_group(&"imposters"): m.visible = on)

func _physics_process(_dt: float) -> void:
	for car: Car in get_tree().get_nodes_in_group(&"cars"): roadside.knock(car.global_transform, car.spec.size)

func _process(_dt: float) -> void:
	_tick += 1
	var cam := get_viewport().get_camera_3d()
	if cam == null or _tick % 6 != 0:
		return
	var inside := tunnel_depth(cam.global_position)
	ambience.follow(cam.global_position, Ambience.echo(inside))
	SoftShadows.harden(light.sun, inside > -90.0, light.spread)
	light.shelter = smoothstep(0.0, 45.0, inside)
	light.exposure_target = lerpf(1.0, 1.7, smoothstep(0.0, 45.0, inside))

## Metres to the nearer opening: positive inside the tunnel, negative outside, far outside on the hill above it.
func tunnel_depth(at: Vector3) -> float:
	var d := curve.get_closest_offset(at)
	var depth := minf(d - CoastLayout.TUNNEL.x, CoastLayout.TUNNEL.y - d)
	if depth > 0.0:
		var here := road_transform(d).affine_inverse() * at
		if absf(here.x) > 8.0 or here.y < -1.0 or here.y > 7.0: return -1000.0
	return depth

func roof() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 15: out.append(road_transform(lerpf(CoastLayout.TUNNEL.x, CoastLayout.TUNNEL.y, i / 14.0)).origin)
	return out

func take_weather(w: Dictionary) -> void:
	ocean.swell = w.swell

func bank(offset: float) -> float:
	return layout.bank(offset)

func bend(offset: float) -> float:
	return layout.bend(offset)

func tunnel() -> Vector2:
	return CoastLayout.TUNNEL

func is_lost(at: Vector3) -> bool:
	return super(at) or at.y < -0.4 or at.y < terrain.height(at.x, at.z) - 4.0
