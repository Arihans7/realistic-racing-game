shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// Dust and mud on a motorbike, drawn over its own materials: thickest low down and behind the wheels.
uniform float dirt : hint_range(0.0, 1.0) = 0.0;
uniform vec3 dirt_color : source_color = vec3(0.45, 0.36, 0.25);
uniform vec3 shift = vec3(0.0);
varying vec3 at;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float noise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() { at = VERTEX + shift; }

void fragment() {
	float spots = noise(at * 9.0) * 0.55 + noise(at * 31.0) * 0.3 + noise(at * 110.0) * 0.15;
	float low = clamp(0.95 - at.y * 0.95, 0.0, 1.0);
	ALBEDO = dirt_color * (0.75 + 0.4 * spots);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	ALPHA = smoothstep(0.0, 0.45, dirt * (0.55 + low) - spots * 0.55) * clamp(dirt * 1.4, 0.0, 0.85);
}
