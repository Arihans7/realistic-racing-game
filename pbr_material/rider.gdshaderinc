// Shared by leathers and helmet. The resting place of every point is in the texture coordinates (tools/prepare_rider.py).
#include "res://weather/weather.gdshaderinc"
uniform vec3 color : source_color = vec3(0.02, 0.09, 0.42);
uniform float dirt : hint_range(0.0, 1.0) = 0.0;
uniform vec3 dirt_color : source_color = vec3(0.45, 0.36, 0.25);
varying vec3 rest;      // x right, y up, z ahead, metres

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float noise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
// 1 inside a shape whose edge lies at d = 0, sharp at any distance
float inside(float d) { return 1.0 - smoothstep(-0.5, 0.5, d / max(fwidth(d), 0.00005)); }
float line(float d, float wide) { return 1.0 - smoothstep(0.0, 1.0, (abs(d) - wide * 0.5) / max(fwidth(d), 0.0004)); }
// Tilts the normal by a height in metres that is known at every pixel; works in any pose (after M. Mikkelsen).
vec3 raised(vec3 normal, vec3 at, float height) {
	vec3 dx = dFdx(at), dy = dFdy(at);
	vec3 r1 = cross(dy, normal), r2 = cross(normal, dx);
	float det = dot(dx, r1);
	vec3 slope = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	return normalize(abs(det) * normal - slope);
}
float dust_on(vec3 at) {
	float spots = noise3(at * 9.0) * 0.55 + noise3(at * 31.0) * 0.3 + noise3(at * 110.0) * 0.15;
	return smoothstep(0.0, 0.45, dirt * (0.55 + clamp(1.0 - at.y * 0.7, 0.0, 1.0)) - spots * 0.55) * clamp(dirt * 1.3, 0.0, 0.8);
}
