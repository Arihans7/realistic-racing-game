shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Rain on the visor of a helmet, from inside: drops show the world upside down and stream outwards in the wind.
#include "res://weather/weather.gdshaderinc"
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float amount = 1.0;
uniform float run = 0.0;         // how far the wind has driven the drops
uniform float beat = 0.0;        // seconds
uniform float wind = 0.0;        // 0 standing .. 1 fast

vec3 lying(vec2 p, float size, float share) {
	vec2 q = p / size, cell = floor(q);
	vec2 h = hash22(cell), g = hash22(cell + 41.7);
	float life = fract(beat * mix(0.10, 0.22, g.y) + h.y);      // lands, stays, is blown away
	vec2 d = fract(q) - 0.5 - (h - 0.5) * 0.45;
	float r = mix(0.10, 0.30, h.x * h.y) * smoothstep(0.0, 0.05, life) * (1.0 - smoothstep(0.75, 1.0, life));
	float in_it = smoothstep(r, r * 0.7, length(d)) * step(g.x, share) * step(0.01, r);
	return vec3(d / max(r, 0.01) * in_it, in_it);
}

vec3 streaming(vec2 p) {
	float turn = atan(p.y + 0.35, p.x) * 26.0, far = length(p + vec2(0.0, 0.35));
	vec2 cell = vec2(floor(turn), 0.0);
	vec2 c = hash22(cell);
	float along = far * 5.0 - run * mix(0.6, 1.4, c.x) + c.y * 7.0;
	vec2 h = hash22(vec2(cell.x, floor(along)));
	vec2 d = vec2((fract(turn) - 0.5 - (h.x - 0.5) * 0.4) * far / 26.0, (fract(along) - 0.5) / 5.0);
	float r = mix(0.004, 0.008, h.y);
	float head = smoothstep(r, r * 0.6, length(d * vec2(1.0, 0.6)));
	float tail = smoothstep(r * 0.5, r * 0.2, abs(d.x)) * step(d.y, 0.0) * smoothstep(-0.09, 0.0, d.y);
	return vec3(d / r * head + vec2(d.x / r * 1.5, 0.0) * tail * (1.0 - head), max(head, tail * 0.6)) * step(h.x, 0.25 + 0.4 * wind);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.78, -1.0);
	vec3 a = lying(p, 0.050, 0.55 * amount), b = lying(p + 3.1, 0.024, 0.60 * amount), c = streaming(p) * amount;
	vec3 w = a.z > 0.05 ? a : (c.z > 0.05 ? c : b);
	vec2 uv = clamp(SCREEN_UV + w.xy * vec2(-0.045, 0.07), vec2(0.002), vec2(0.998));
	ALBEDO = textureLod(screen_tex, uv, 1.5).rgb * mix(1.1, 0.66, smoothstep(0.35, 1.0, dot(w.xy, w.xy)));
	ALPHA = clamp(w.z, 0.0, 1.0) * 0.9;
}
