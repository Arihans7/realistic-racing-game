shader_type spatial;
render_mode cull_disabled;      // the model has panels that face inwards
// The Ninja H2's paint: a black mirror. A thin layer of real silver under clear lacquer, fine flakes that light up in the sun.
#include "res://weather/weather.gdshaderinc"
uniform vec3 color : source_color = vec3(0.40, 0.41, 0.435);
uniform vec3 shift = vec3(0.0);
varying vec3 at;
void vertex() { at = VERTEX + shift; }
void fragment() {
	vec3 cell = floor(at * 1500.0);
	vec2 h = hash22(cell.xy + cell.z * 7.7), g = hash22(cell.yz + cell.x * 3.3);
	float near = 1.0 - smoothstep(0.0004, 0.0016, length(fwidth(at)));
	vec3 tilt = vec3(h, g.x) - 0.5;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = color * mix(0.72, 1.0, facing);
	METALLIC = 1.0;
	ROUGHNESS = 0.17;
	// the model's side panels are flat sheets; a real fairing is a little round and so catches the horizon
	vec3 upward = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec3 sideways = (VIEW_MATRIX * MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
	float sheet = smoothstep(0.75, 0.97, abs(dot(NORMAL, sideways)));
	NORMAL = normalize(NORMAL + upward * sheet * clamp((at.y - 0.56) * 1.1, -0.25, 0.30) + tilt * 0.10 * near);
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.015;
	float close = weather_rain * (1.0 - smoothstep(2.5, 9.0, length(VERTEX)));
	if (close > 0.0) {
		vec4 w = beads(at, 0.009) + beads(at + 3.7, 0.016);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(w.xyz, 0.0)).xyz * 0.55 * close);
	}
}
