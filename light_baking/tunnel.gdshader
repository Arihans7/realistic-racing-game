shader_type spatial;
// Concrete with its light already baked into the vertices (COLOR.rgb x 6). Alpha 0 marks baked surfaces.
uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float baked = 1.0;
void fragment() {
	vec2 uv = UV.yx * vec2(1.0, 1.0);
	vec3 c = texture(color_tex, uv).rgb * tint;
	vec3 arm = texture(arm_tex, uv).rgb;
	float grime = texture(noise_tex, UV2.yx / vec2(37.0, 9.0)).r;
	float streak = texture(noise_tex, vec2(UV2.y / 11.0, UV2.x / 40.0)).r;
	c = mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, 0.5) * mix(0.62, 1.12, smoothstep(0.25, 0.7, grime * 0.7 + streak * 0.3));
	ALBEDO = c;
	ROUGHNESS = arm.g;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	float in_tunnel = 1.0 - COLOR.a;
	AO = mix(1.0, 0.0, in_tunnel * baked);
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = c * COLOR.rgb * 6.0 * in_tunnel * baked;
}
