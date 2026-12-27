shader_type spatial;
render_mode cull_back;
#include "res://weather/weather.gdshaderinc"
// Tinted windows, nearly clear covers over the lamps. Seen from inside there is no glass, as the eye ignores it.
uniform float cover = 0.0;                             // 1: a clear cover over a lamp, wherever it is
uniform vec3 tint : source_color = vec3(0.075, 0.09, 0.095);
uniform float depth = 0.10;                            // how much of the tint a cover shows
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float lamp = max(cover, max(step(at.z, -2.05), step(1.55, at.z) * step(at.y, 0.86)));
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = tint;
	ROUGHNESS = 0.02;
	SPECULAR = mix(0.7, 0.35, lamp);
	ALPHA = clamp(mix(0.58, depth, lamp) + edge * mix(0.5, 0.15, lamp), 0.0, 1.0);
	float close = weather_rain * (1.0 - smoothstep(2.5, 9.0, length(VERTEX)));
	if (close > 0.0) {
		vec4 w = beads(at, 0.012) + beads(at + 3.7, 0.021);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(w.xyz, 0.0)).xyz * 0.6 * close);
		ALPHA = clamp(ALPHA + w.w * 0.12 * close, 0.0, 1.0);
	}
}
