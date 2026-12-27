shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
// Laid over the tarmac while it is wet: mirrors what the picture already shows, cars and lamps above all.
// A miss leaves the road as it is, because the tarmac below reflects the sky by itself.
#include "res://weather/weather.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float wetness = 0.0;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float seen_z(vec2 uv, mat4 back) {
	vec4 p = back * vec4(uv * 2.0 - 1.0, textureLod(depth_tex, uv, 0.0).r, 1.0);
	return p.z / p.w;
}

void fragment() {
	float wet = max(wetness, weather_wet * step(0.5, COLOR.a));
	float dist = length(VERTEX);
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
	if (wet > 0.02 && dist < 90.0) {
		float big = texture(noise_tex, UV2 / 47.0).r, mid = texture(noise_tex, UV2 / 9.0 + 0.37).r;
		float puddle = road_puddle(UV2, big, mid, wet);
		vec3 d = VERTEX / dist;
		vec2 bend = vec2(mid - 0.5, big - 0.5) * 0.02 * (1.0 - puddle);
		float near = 1.0 - smoothstep(14.0, 38.0, dist);
		if (weather_rain * near > 0.0) bend += drop_rings(world.xz) * weather_rain * near * mix(0.02, 0.05, puddle);
		vec3 n = normalize(NORMAL + (VIEW_MATRIX * vec4(bend.x, 0.0, bend.y, 0.0)).xyz);
		float mirror = 0.02 + 0.98 * pow(1.0 - clamp(dot(-d, n), 0.0, 1.0), 5.0);
		float strength = clamp(mirror * 2.4, 0.0, 0.92) * mix(0.42, 1.0, puddle) * wet * smoothstep(90.0, 60.0, dist);
		if (strength > 0.03) {
			vec3 r = reflect(d, n);
			float t = 0.12 + dist * 0.006, last = 0.0;
			t *= 0.7 + 0.6 * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
			for (int i = 0; i < 15; i++) {
				vec3 p = VERTEX + r * t;
				vec4 c = PROJECTION_MATRIX * vec4(p, 1.0);
				vec2 uv = c.xy / c.w * 0.5 + 0.5;
				if (c.w <= 0.0 || uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) break;
				float gap = seen_z(uv, INV_PROJECTION_MATRIX) - p.z;      // + : the ray is behind what the picture shows
				if (gap > 0.0 && gap < min(0.30 + (t - last) * 1.1, 1.3)) {
					float a = last, b = t;
					for (int k = 0; k < 4; k++) {
						float m = (a + b) * 0.5;
						vec3 q = VERTEX + r * m;
						vec4 e = PROJECTION_MATRIX * vec4(q, 1.0);
						uv = e.xy / e.w * 0.5 + 0.5;
						if (seen_z(uv, INV_PROJECTION_MATRIX) > q.z) b = m; else a = m;
					}
					vec2 rim = smoothstep(vec2(0.0), vec2(0.06), uv) * smoothstep(vec2(1.0), vec2(0.94), uv);
					ALBEDO = min(textureLod(screen_tex, uv, mix(clamp(1.0 + b * 0.9, 1.0, 4.5), clamp(b * 0.12, 0.0, 2.0), puddle)).rgb, vec3(20.0));
					ALPHA = strength * rim.x * rim.y;
					break;
				}
				last = t;
				t *= 1.42;
			}
		}
	}
}
