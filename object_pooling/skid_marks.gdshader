shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying flat vec4 piece;   // strength at start and end, rut, random
varying vec3 at;
void vertex() {
	piece = INSTANCE_CUSTOM;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 0.9985;                       // a hair towards the camera, so far marks do not flicker into the road
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float strength = mix(piece.x, piece.y, UV.y);
	float side = smoothstep(0.0, 0.14, UV.x) * smoothstep(1.0, 0.86, UV.x);
	float grain = texture(noise_tex, at.xz * 0.9).r;
	float tread = 0.75 + 0.25 * smoothstep(0.1, 0.25, abs(fract(UV.x * 4.0) - 0.5));
	ALBEDO = mix(vec3(0.012), vec3(0.075, 0.055, 0.035), piece.z);
	ROUGHNESS = mix(0.62, 1.0, piece.z);
	SPECULAR = 0.3;
	ALPHA = strength * side * tread * smoothstep(0.1, 0.6, grain + strength * 0.4) * mix(0.8, 0.5, piece.z) * smoothstep(170.0, 90.0, length(VERTEX));
}
