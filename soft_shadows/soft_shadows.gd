class_name SoftShadows
extends RefCounted
## Sun shadows whose edges spread with the distance to what throws them.

const SPREAD := 0.5      # width of the sun in the sky, degrees

static func setup(sun: DirectionalLight3D, reach: float) -> void:
	sun.light_angular_distance = SPREAD
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = reach
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.0

## Hard edges near a tunnel: a far hill would spread its shadow right through the rock.
static func harden(sun: DirectionalLight3D, hard: bool, spread := SPREAD) -> void:
	sun.light_angular_distance = 0.0 if hard else spread
