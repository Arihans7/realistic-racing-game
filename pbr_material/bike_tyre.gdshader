shader_type spatial;
render_mode cull_disabled;      // the model's tyres face inwards
// A sport tyre for a mesh without one: sickle-shaped grooves in the tread, a plain edge for the lean, ribbed sidewalls.
#include "res://pbr_material/rider.gdshaderinc"
uniform float radius = 0.33;
uniform float half_wide = 0.10;
void vertex() { rest = VERTEX; }
float cut(float along, float u, float bend, float from, float to, float wide) {      // metres from a groove's middle, as a depth 0..1
	const float PITCH = 0.150;
	float d = abs(fract(along / PITCH - bend * pow(u, 1.35)) - 0.5) * PITCH;
	float ends = smoothstep(from, from + 0.06, u) * (1.0 - smoothstep(to - 0.10, to, u));
	return (1.0 - smoothstep(wide * 0.55, wide, d / max(ends, 0.05))) * step(0.01, ends);
}
void fragment() {
	float r = length(rest.yz), turn = atan(rest.z, rest.y);
	float u = abs(rest.x) / half_wide, along = turn * radius + (rest.x > 0.0 ? 0.075 : 0.0);
	float tread = smoothstep(radius - half_wide * 0.86, radius - half_wide * 0.80, r);
	float px = length(fwidth(rest)), mid = 1.0 - smoothstep(0.0015, 0.0060, px);
	float groove = max(cut(along, u, 0.95, 0.04, 0.66, 0.0040), cut(along + 0.062, u, 0.80, 0.34, 0.84, 0.0034)) * tread;
	float height = -groove * 0.0018 * mid;
	// the sidewall: rings, fine ribs and a raised band
	float side = 1.0 - tread, deep = radius - r;
	float rings = max(line(deep - half_wide * 0.90, 0.0014), line(deep - half_wide * 1.22, 0.0012));
	float ribs = step(0.5, fract(turn * 150.0)) * step(half_wide * 0.92, deep) * step(deep, half_wide * 1.02);
	height += side * (rings * 0.0010 + ribs * 0.0005) * mid;
	float grain = noise3(rest * 420.0) * 0.6 + noise3(rest * 1100.0) * 0.4;
	float near = 1.0 - smoothstep(0.0005, 0.0020, px);
	height += grain * 0.0003 * near;
	float worn = tread * (1.0 - smoothstep(0.55, 0.92, u));      // ridden bare and grey in the middle, shiny black at the edge
	vec3 c = mix(vec3(0.0125), vec3(0.030, 0.0295, 0.029), worn * (0.75 + 0.5 * noise3(rest * 30.0)));
	c *= 1.0 - 0.75 * groove;
	ALBEDO = c * (0.85 + 0.3 * grain * near);
	ROUGHNESS = mix(0.66, 0.86, worn);
	SPECULAR = 0.35 * (1.0 - groove);
	NORMAL = raised(NORMAL, VERTEX, height);
	float wet = clamp(weather_rain, 0.0, 1.0);
	ALBEDO *= 1.0 - 0.35 * wet;
	ROUGHNESS = mix(ROUGHNESS, 0.28, wet * 0.7);
}
