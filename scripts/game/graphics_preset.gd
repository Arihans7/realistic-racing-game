class_name GraphicsPreset
extends RefCounted
## High is tuned for 60 fps at 1080p on an RTX 3050 Laptop. Ultra is for stronger cards.

const TABLE := {
	&"high": {"scale": 0.67, "shadow": 4096, "soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, "fog": 64.0},
	&"ultra": {"scale": 1.0, "shadow": 8192, "soft": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "fog": 160.0},
}

static func apply(name: StringName, viewport: Viewport, env: Environment) -> void:
	var p: Dictionary = TABLE[name]
	viewport.use_taa = false   # FSR 2 smooths over time by itself, also at full size
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	viewport.scaling_3d_scale = p.scale
	viewport.fsr_sharpness = 0.35
	viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_8X
	env.ssao_enabled = false   # replaced by our own cheaper pass, see ambient_occlusion/
	env.volumetric_fog_length = p.fog
	RenderingServer.directional_shadow_atlas_set_size(p.shadow, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p.soft)
