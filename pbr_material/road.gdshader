shader_type spatial;
#include "res://weather/weather.gdshaderinc"
// Tarmac from a scanned texture, with painted edge lines, a worn racing line and dusty edges.
// UV: metres / tile. UV2.x: metres from the centre, UV2.y: metres along.
uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float half_width = 6.0;
uniform float lines = 1.0;
uniform float wetness = 0.0;
uniform float baked = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float big = texture(noise_tex, UV2 / 47.0).r;
	float mid = texture(noise_tex, UV2 / 9.0 + 0.37).r;
	vec3 c = texture(color_tex, UV).rgb * tint;
	vec3 arm = texture(arm_tex, UV).rgb;
	c *= mix(0.72, 1.18, big);
	float x = UV2.x;
	float wear = exp(-pow((abs(x) - 0.85) / 0.5, 2.0)) * smoothstep(0.25, 0.7, mid + big * 0.3);
	c *= mix(1.0, 0.72, wear * lines);
	float rough = arm.g * mix(1.0, 0.86, wear);
	float edge = smoothstep(half_width - 0.9, half_width, abs(x) + (mid - 0.5) * 1.2);
	c = mix(c, vec3(0.20, 0.16, 0.10) * mix(0.6, 1.2, mid), edge * 0.7);
	// tyre marks where cars brake, in separate runs of a pair of dark streaks
	float brake = (1.0 - COLOR.r) * step(0.99, COLOR.a);
	float run = floor(UV2.y / 23.0);
	for (int k = 0; k < 3; k++) {
		vec2 r = fract(sin(vec2(run * 12.9898 + float(k) * 78.233, run * 39.425 + float(k) * 17.17)) * 43758.5453);
		float middle = (r.x - 0.5) * 6.0 + (fract(UV2.y / 23.0) - 0.5) * (r.y - 0.5) * 1.2;
		float t = abs(abs(x - middle) - 0.8);
		float along = smoothstep(0.0, 0.25, fract(UV2.y / 23.0)) * smoothstep(1.0, 0.7, fract(UV2.y / 23.0));
		float mark = smoothstep(0.17, 0.08, t) * along * step(r.y, brake * 1.3) * (0.55 + 0.45 * mid);
		c *= mix(1.0, 0.45, mark);
		rough *= mix(1.0, 0.85, mark);
	}
	// repaired patches, darker and smoother than the old tarmac
	vec2 cell = vec2(floor((x + 6.0) / 3.0), floor(UV2.y / 31.0));
	vec2 pr = fract(sin(vec2(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)))) * 43758.5453);
	vec2 in_cell = abs(vec2(fract((x + 6.0) / 3.0), fract(UV2.y / 31.0)) - 0.5) * vec2(3.0, 31.0);
	float patch_here = step(pr.x, 0.11) * (1.0 - smoothstep(-0.03, 0.03, max(in_cell.x - 1.2, in_cell.y - 2.0 - pr.y * 7.0)));
	c = mix(c, c * vec3(0.60, 0.61, 0.64), patch_here);
	// sand blown in from the beach
	float sand = (1.0 - COLOR.g) * step(0.99, COLOR.a);
	float drift = smoothstep(0.62, 0.95, abs(x) / half_width * 0.55 + sand * 0.45 + (mid - 0.5) * 0.7 + (big - 0.5) * 0.4) * sand;
	c = mix(c, vec3(0.42, 0.32, 0.21) * mix(0.8, 1.15, mid), drift * 0.85);
	rough = mix(rough, 0.95, drift);
	float aa = fwidth(x) + 0.004;
	float side = 1.0 - smoothstep(0.06, 0.06 + aa, abs(abs(x) - (half_width - 0.55)));
	float dash = (1.0 - smoothstep(0.06, 0.06 + aa, abs(x))) * step(fract(UV2.y / 9.0), 0.36);
	float paint = max(side, dash) * lines * smoothstep(0.22, 0.42, mid + 0.12) * (1.0 - drift * 0.8) * (1.0 - patch_here * 0.9);
	c = mix(c, vec3(0.74), paint * 0.85);
	rough = mix(rough, 0.55, paint);
	float open = step(0.5, COLOR.a);       // no rain and little dust in the tunnel
	float dust = weather_dust * mix(0.25, 1.0, open);
	if (dust > 0.0) {
		// sand lies at the edges and in patches, and thin ribbons of it snake over the road with the wind
		float lies = smoothstep(0.55, 1.0, abs(x) / half_width * 0.75 + (mid - 0.5) * 0.9 + (big - 0.5) * 0.7);
		vec2 way = vec2(dot(world.xz, vec2(0.92, 0.39)), dot(world.xz, vec2(-0.39, 0.92)));
		float snake = texture(noise_tex, vec2(way.x / 40.0 - cloud_time * 0.30, way.y / 2.6 + 0.05 * sin(way.x / 7.0 - cloud_time * 1.9))).r;
		float gust = texture(noise_tex, vec2(way.x / 120.0 - cloud_time * 0.11, way.y / 60.0)).r;
		float ribbon = smoothstep(0.46, 0.86, snake) * smoothstep(0.34, 0.62, gust);
		float cover = clamp(lies * 0.85 + ribbon * 0.45 * open + 0.16, 0.0, 0.92) * dust;
		c = mix(c, DUST_COLOR * mix(0.8, 1.15, mid), cover);
		rough = mix(rough, 0.95, cover);
	}
	float wet = max(wetness, weather_wet * open);
	float puddle = wet > 0.0 ? road_puddle(UV2, big, mid, wet) : 0.0;
	c *= mix(1.0, mix(0.50, 0.34, puddle), wet);
	ALBEDO = c;
	ROUGHNESS = mix(mix(rough, 0.30, wet), 0.03, puddle);
	SPECULAR = mix(0.5, 0.6, wet);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = mix(mix(1.0, 0.55, wet), 0.05, puddle);
	float near = 1.0 - smoothstep(14.0, 38.0, length(VERTEX));
	if (weather_rain * open * near > 0.0) {
		vec2 hit = drop_rings(world.xz) * weather_rain * near * mix(0.10, 0.26, puddle);
		NORMAL_MAP = vec3(NORMAL_MAP.xy * mix(1.0, 0.1, puddle) + 0.5 * mix(0.0, 0.9, puddle) + hit, NORMAL_MAP.z);
		NORMAL_MAP_DEPTH = 1.0;
	}
	// vertex alpha 0: inside a tunnel, light is baked into the vertex colour
	float in_tunnel = (1.0 - COLOR.a) * baked;
	AO = arm.r * (1.0 - in_tunnel);
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = c * COLOR.rgb * 6.0 * in_tunnel;
}
