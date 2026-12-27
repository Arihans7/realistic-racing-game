shader_type spatial;
render_mode cull_disabled;
#include "res://weather/weather.gdshaderinc"
// Painted kerb: worn red and white blocks 1.6 m long. UV2.y is metres along the lap.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
void fragment() {
	float n = texture(noise_tex, UV2 / 3.0).r;
	float grit = texture(noise_tex, UV2 * 1.7).r;
	float w = fwidth(UV2.y) / 1.6;
	float s = fract(UV2.y / 3.2) * 2.0;
	float red = smoothstep(1.0 - w, 1.0 + w, s) * (1.0 - smoothstep(2.0 - w, 2.0, s));
	vec3 paint = mix(vec3(0.62, 0.61, 0.57), vec3(0.42, 0.035, 0.02), red);
	float worn = smoothstep(0.42, 0.66, n * 0.6 + grit * 0.45);
	ALBEDO = mix(paint, vec3(0.17, 0.16, 0.15), worn * 0.65) * mix(0.7, 1.05, grit);
	ALBEDO *= mix(1.0, 0.65, weather_wet);
	ROUGHNESS = mix(mix(0.5, 0.85, worn), 0.22, weather_wet);
}
