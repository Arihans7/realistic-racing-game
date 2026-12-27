class_name VolumetricLight
extends RefCounted
## Light shafts: thin mist that the sun and lamps light up from within.

static func setup(env: Environment) -> void:
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0022
	env.volumetric_fog_albedo = Color(1.0, 0.95, 0.9)
	env.volumetric_fog_anisotropy = 0.72
	env.volumetric_fog_ambient_inject = 0.15
	env.volumetric_fog_sky_affect = 0.0
