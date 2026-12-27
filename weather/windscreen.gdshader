shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_front, shadows_disabled;
// The car's glass seen from inside while it rains: every drop shows the world behind it upside down, wind drives them along, two wipers clear them.
#include "res://weather/weather.gdshaderinc"
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform vec3 base;               // middle of the windscreen's lower edge, on the car
uniform vec3 up_way = vec3(0.0, 0.5, 0.86);      // from there to the upper edge
uniform float half_width = 0.7;
uniform float height = 0.6;
uniform float dim = 1.0;         // how much light a tinted inner pane lets through
uniform float amount = 1.0;
uniform float run = 0.0;         // metres the wind has driven the drops
uniform float beat = 0.0;        // the wipers' own clock, seconds
uniform float stroke = 1.15;     // seconds there and back
varying vec3 at;
varying vec3 out_way;
void vertex() {
	at = VERTEX;
	out_way = NORMAL;
}

// Lying drops. Each cell holds one that arrives some time after the wiper has passed.
vec3 lying(vec2 p, float size, float age, float share) {
	vec2 q = p / size, cell = floor(q);
	vec2 h = hash22(cell), g = hash22(cell + 41.7);
	vec2 d = fract(q) - 0.5 - (h - 0.5) * 0.45;
	d.y *= mix(0.8, 1.15, g.x);
	float grown = smoothstep(g.y * 1.1, g.y * 1.1 + 0.12, age);
	float r = mix(0.12, 0.36, h.x * h.y) * grown;
	float in_it = smoothstep(r, r * 0.75, length(d)) * step(g.x, share) * step(0.01, grown);
	return vec3(d / max(r, 0.01) * in_it, in_it);
}
// Drops that the wind pushes along, each with a thin wet track behind it.
vec3 running(vec2 p, float age) {
	vec2 grid = vec2(0.030, 0.17);
	float col = floor(p.x / grid.x);
	vec2 c = hash22(vec2(col, 3.7));
	p.x += sin(p.y * 38.0 + c.x * 6.0) * 0.003;
	p.y -= run * mix(0.5, 1.3, c.y) + c.x;
	vec2 cell = vec2(col, floor(p.y / grid.y));
	vec2 h = hash22(cell);
	vec2 d = (fract(p / grid) - 0.5) * grid - vec2((h.x - 0.5) * 0.012, 0.0);
	float r = mix(0.0022, 0.0048, h.y);
	float head = smoothstep(r, r * 0.7, length(d * vec2(1.0, 0.75)));
	float tail = smoothstep(r * 0.45, r * 0.2, abs(d.x)) * step(d.y, 0.0) * smoothstep(-0.075, 0.0, d.y);
	float on = step(h.x, 0.55) * smoothstep(0.15, 0.4, age);
	return vec3(d / r * head + vec2(d.x / r * 1.6, 0.0) * tail * (1.0 - head), max(head, tail * 0.7)) * on;
}

void fragment() {
	if (abs(at.x) < half_width * 0.85 && at.y < base.y - 0.03 && at.z < base.z + 1.4) discard;      // the cover of the instruments
	vec3 n = normalize(out_way);
	bool front = n.z < -0.25 && at.z < base.z + abs(up_way.z) * height + 0.15;
	vec2 p = front ? vec2(at.x, dot(at - base, up_way)) : (abs(n.x) > 0.5 ? vec2(-at.y, at.z) : vec2(at.x, at.z));
	float age = 9.0;
	float blade = 0.0;
	if (front) {
		for (int i = 0; i < 2; i++) {
			vec2 pivot = vec2(i == 0 ? -half_width * 0.70 : half_width * 0.02, -0.035);
			float reach = i == 0 ? min(height * 0.96, half_width * 1.06) : min(height * 0.88, half_width * 0.98);
			vec2 d = p - pivot;
			float far = length(d), turn = atan(d.y, d.x);
			const float FROM = 0.06, TO = 1.72;
			float now = mix(FROM, TO, 0.5 - 0.5 * cos(beat / stroke * TAU));
			float k = (turn - FROM) / (TO - FROM);
			if (k > 0.0 && k < 1.0 && far > reach * 0.22 && far < reach) {
				float u = acos(1.0 - 2.0 * k) / TAU, phase = fract(beat / stroke);
				age = min(age, min(fract(phase - u), fract(phase - 1.0 + u)) * stroke);
			}
			float off = abs(turn - now) * far;
			blade = max(blade, smoothstep(0.0075, 0.0055, off) * step(reach * 0.22, far) * step(far, reach));
			blade = max(blade, smoothstep(0.0045, 0.0030, off) * step(far, reach * 0.62) * step(0.0, d.y + 0.03));
		}
	}
	vec3 a = lying(p, 0.0125, age, 0.75 * amount), b = lying(p + 3.1, 0.0060, age, 0.85 * amount), c = running(p, age) * amount;
	vec3 w = a.z > 0.05 ? a : (c.z > 0.05 ? c : b);
	vec2 bend = vec2(w.x, w.y) * vec2(1.0, front ? 1.0 : 0.6);
	float rim = dot(w.xy, w.xy);
	vec2 uv = clamp(SCREEN_UV + bend * vec2(-0.055, 0.085), vec2(0.002), vec2(0.998));
	vec3 through = textureLod(screen_tex, uv, 1.5).rgb * mix(1.12, 0.62, smoothstep(0.35, 1.0, rim));
	ALBEDO = mix(through * dim, vec3(0.004), blade);
	ALPHA = max(clamp(w.z, 0.0, 1.0) * 0.94, blade);
}
