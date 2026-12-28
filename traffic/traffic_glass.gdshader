shader_type spatial;
render_mode cull_disabled;
// Windows, and clear covers over the lamps (UV.x: 0 window, 1 cover). Tinted a little more than the player's car: nobody sits inside.
varying flat float kind;
uniform float tint = 0.80;
void vertex() { kind = floor(UV.x); }
void fragment() {
	float edge = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	ALBEDO = vec3(0.02, 0.024, 0.026);
	ROUGHNESS = 0.03;
	SPECULAR = kind > 0.5 ? 0.35 : 0.7;
	ALPHA = clamp((kind > 0.5 ? 0.06 : tint) + edge * 0.3, 0.0, 1.0);
}
