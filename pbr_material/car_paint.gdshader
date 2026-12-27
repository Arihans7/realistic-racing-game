shader_type spatial;
#include "res://weather/weather.gdshaderinc"
// Bodywork: metallic paint with flakes under clear coat where the sheet's alpha says so, the sheet's own materials elsewhere, dirt on top.
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic;
uniform vec3 paint : source_color = vec3(0.03, 0.17, 0.02);
uniform float dirt : hint_range(0.0, 1.0) = 0.0;
uniform vec3 dirt_color : source_color = vec3(0.45, 0.36, 0.25);
uniform bool wheel = false;
varying vec3 at;
varying vec3 out_dir;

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

void vertex() {
	at = VERTEX;
	out_dir = NORMAL;
}

void fragment() {
	vec4 sheet = texture(color_map, UV);
	vec3 orm = texture(orm_map, UV).rgb;
	float painted = smoothstep(0.35, 0.65, sheet.a);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);

	// flakes: tiny mirrors at random angles, gone before they would flicker in the distance
	vec3 cell = floor(at * 1400.0);
	float near = 1.0 - smoothstep(0.35, 1.1, length(fwidth(at)) * 1400.0);
	vec3 tilt = vec3(hash(cell), hash(cell + 7.7), hash(cell + 3.1)) - 0.5;
	vec3 coat = paint * mix(0.62, 1.12, facing);
	vec3 base = mix(sheet.rgb, coat, painted);

	float spots = noise(at * 9.0) * 0.55 + noise(at * 31.0) * 0.3 + noise(at * 110.0) * 0.15;
	float low = wheel ? 0.55 : clamp(0.95 - at.y * 1.05, 0.0, 1.0) + 0.22 * clamp(out_dir.y, 0.0, 1.0) + 0.15 * smoothstep(1.4, 2.0, at.z);
	float dusty = smoothstep(0.0, 0.45, dirt * (0.55 + low) - spots * 0.55) * clamp(dirt * 1.4, 0.0, 0.85);

	ALBEDO = mix(base, dirt_color * (0.75 + 0.4 * spots), dusty);
	METALLIC = mix(mix(orm.b, 0.78, painted), 0.0, dusty);
	ROUGHNESS = mix(mix(max(orm.g, 0.12), 0.30, painted), 0.95, dusty);
	SPECULAR = 0.5;
	AO = mix(1.0, orm.r * COLOR.r, 0.85);     // baked shading: in the sheet, or in the vertices of cars without one
	AO_LIGHT_AFFECT = 0.25;
	NORMAL = normalize(NORMAL + tilt * 0.30 * near * painted * (1.0 - dusty));
	CLEARCOAT = painted * (1.0 - dusty);
	CLEARCOAT_ROUGHNESS = 0.03;
	float close = weather_rain * (1.0 - smoothstep(2.5, 9.0, length(VERTEX)));
	if (close > 0.0 && !wheel) {
		vec4 w = beads(at, 0.011) + beads(at + 3.7, 0.019);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(w.xyz, 0.0)).xyz * 0.55 * close);
		ROUGHNESS = mix(ROUGHNESS, 0.08, clamp(w.w, 0.0, 1.0) * close);
		ALBEDO *= mix(1.0, 0.85, close);
	}
}
