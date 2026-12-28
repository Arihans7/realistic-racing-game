shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;
// Unburnt fuel going off at the end of the exhaust, looked through step by step inside a box: a blue jet at the pipe that swells
// into rolling orange fire, comes off the pipe, tears apart and leaves a breath of soot. Hot gas bends the view behind it.
// Local space: the pipe's mouth is at the origin, the gas flies along +z, one unit is the flame's greatest length.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D noise_tex : filter_linear, repeat_enable;
uniform float age = 0.0;         // seconds since the bang
uniform float seed = 0.0;
uniform float power = 1.0;       // 0.3 a crackle .. 1 a bang
uniform float mouth = 0.05;      // the pipe's radius in units
uniform float blue = 0.5;        // how much of it burns clean
uniform vec3 up = vec3(0.0, 1.0, 0.0);
varying vec3 from;
varying vec3 to;
const float WIDE = 0.34;         // half the box across
const int STEPS = 30;

void vertex() {
	from = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	to = VERTEX;
}

// x how dense the gas is, y how hot
vec2 gas(vec3 p) {
	float front = (0.30 + 0.62 * power) * (1.0 - exp(-age / 0.026)) + age * 0.35;
	float tail = front * 0.92 * smoothstep(0.045, 0.17, age);
	float s = (p.z - tail) / max(front - tail, 0.02);
	if (s < -0.15 || s > 1.25) return vec2(0.0);
	p -= up * (p.z * p.z * 0.05 + age * age * 1.6);                   // hot gas rises
	vec3 q = vec3(p.xy * 2.1, p.z * 0.50 - age * 2.6) + seed * vec3(7.1, 3.7, 5.3);
	float big = texture(noise_tex, q).r;
	float small = texture(noise_tex, q * vec3(2.7, 2.7, 3.2) + vec3(big * 0.35) - vec3(0.0, 0.0, age * 3.0)).r;
	float far = clamp(p.z / 0.7, 0.0, 1.0);
	p.xy += (vec2(big, texture(noise_tex, q + 0.37).r) - 0.5) * 0.30 * far;      // the whole tongue wanders
	float girth = mix(mouth * 1.05, (0.07 + 0.10 * power) * (1.0 + age * 2.0), pow(far, 0.85));
	girth *= sqrt(clamp(1.0 - pow(max(s, 0.0), 2.6), 0.0, 1.0)) * mix(1.0, smoothstep(-0.1, 0.35, s), smoothstep(0.03, 0.08, age));
	float d = 1.0 - length(p.xy) / max(girth, 0.004);
	float torn = mix(0.20, 2.7, clamp(far * 0.9 + age * 3.5, 0.0, 1.0));
	d += (big * 0.62 + small * 0.38 - 0.53) * torn * 1.6;
	d *= smoothstep(1.2, 0.9, s) * smoothstep(1.0, 0.80, p.z) * smoothstep(WIDE, WIDE * 0.75, max(abs(p.x), abs(p.y)));      // never cut off by the box
	float cool = exp(-max(age - 0.040, 0.0) / 0.085);
	return vec2(clamp(d * 1.7, 0.0, 1.0), clamp(0.12 + d * 0.80 + (small - 0.5) * 1.3 - far * 0.12, 0.0, 1.0) * cool);
}

void fragment() {
	vec3 way = to - from;
	// where the line of sight goes into and out of the box
	vec3 lo = vec3(-WIDE, -WIDE, 0.0), hi = vec3(WIDE, WIDE, 1.0);
	vec3 a = (lo - from) / way, b = (hi - from) / way;
	vec3 mn = min(a, b), mx = max(a, b);
	float t0 = max(max(mn.x, max(mn.y, mn.z)), 0.0), t1 = min(mx.x, min(mx.y, mx.z));
	// nothing burns behind bodywork
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	vec3 wall = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	t1 = min(t1, dot(wall - from, way) / dot(way, way));
	if (t1 <= t0) discard;
	float step_t = (t1 - t0) / float(STEPS), len = step_t * length(way);
	float t = t0 + step_t * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))) + seed);
	vec3 light = vec3(0.0);
	float open = 1.0, haze = 0.0;
	float jet = exp(-age / 0.040) * (1.0 - smoothstep(0.05, 0.085, age));
	for (int i = 0; i < STEPS; i++) {
		vec3 p = from + way * t;
		vec2 g = gas(p);
		float r = length(p.xy);
		// the clean part: a thin blue cone at the mouth, violet round its edge
		float cone = exp(-pow(r / (mouth * (0.75 + p.z * 1.2)), 2.0)) * exp(-p.z / (0.07 + 0.16 * blue)) * jet * step(0.0, p.z);
		light += open * (vec3(0.03, 0.14, 1.0) * 46.0 + vec3(0.30, 0.08, 0.75) * 12.0) * cone * len * (0.4 + blue);
		if (g.x > 0.0) {
			float h = g.y;
			vec3 fire = vec3(1.0, 0.045 + 0.20 * h + 0.24 * h * h * h, 0.003 + 0.10 * pow(h, 6.0)) * pow(h, 2.2) * 13.0;
			fire *= 1.0 - (0.45 + 0.5 * blue) * exp(-p.z / (0.05 + 0.13 * blue));
			float thick = 1.0 - exp(-g.x * len * 15.0);
			vec3 soot = vec3(0.05, 0.047, 0.045);
			light += open * thick * (fire + soot);
			open *= 1.0 - thick * mix(0.62, 0.90, h);
		}
		haze += clamp(1.0 - r / (WIDE * 0.8), 0.0, 1.0) * smoothstep(0.0, 0.1, p.z) * smoothstep(1.0, 0.6, p.z) * len;
		t += step_t;
	}
	float fade = 1.0 - smoothstep(0.17, 0.34, age);
	haze *= smoothstep(0.0, 0.04, age) * fade * power;
	float dist = length(way);
	vec3 mid = from + way * mix(t0, t1, 0.5);
	vec2 bend = vec2(texture(noise_tex, vec3(mid.xy * 3.0, mid.z * 2.5 - age * 5.0)).r, texture(noise_tex, vec3(mid.yx * 3.0 + 0.4, mid.z * 2.5 - age * 5.0)).r) - 0.5;
	vec3 behind = textureLod(screen_tex, SCREEN_UV + bend * haze * 0.10 / max(length((MODEL_MATRIX * vec4(way, 0.0)).xyz), 0.6), 0.0).rgb;
	open = mix(1.0, open, fade);
	ALBEDO = behind * open + light * fade;
	ALPHA = clamp(haze * 8.0 + (1.0 - open) * 4.0 + dot(light, vec3(4.0)), 0.0, 1.0);
}
