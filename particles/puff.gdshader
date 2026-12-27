shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
// Smoke and dust: each picture shades like a soft ball, and low sun shines through it.
uniform sampler2D puff_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 tint : source_color = vec3(0.8);
uniform float soft = 0.6;
uniform float strength = 1.0;
uniform vec2 near = vec2(0.8, 6.5);
varying vec2 turn;
void vertex() {
	mat4 face = mat4(normalize(INV_VIEW_MATRIX[0]) * length(MODEL_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]) * length(MODEL_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	turn = vec2(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x));
	VERTEX.xy = vec2(VERTEX.x * turn.x - VERTEX.y * turn.y, VERTEX.x * turn.y + VERTEX.y * turn.x);
	MODELVIEW_MATRIX = VIEW_MATRIX * face;
}
void fragment() {
	vec4 c = texture(puff_tex, UV) * COLOR;
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	p = vec2(p.x * turn.x - p.y * turn.y, p.x * turn.y + p.y * turn.x);
	NORMAL = normalize(vec3(p * 0.9, 0.55));
	ALBEDO = tint * c.rgb;
	BACKLIGHT = tint * 0.75;
	ROUGHNESS = 1.0;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	ALPHA = c.a * strength * clamp(gap / soft, 0.0, 1.0) * smoothstep(near.x, near.y, -VERTEX.z);     // thin near the camera, so that the car stays in sight
}
