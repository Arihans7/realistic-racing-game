shader_type spatial;
render_mode cull_disabled;
// Water colour by depth, foam on crests and along the shore, small ripples that fade into roughness with distance.
uniform vec4 waves[8];
uniform float time = 0.0;
uniform float swell = 1.0;
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D ripple_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 deep : source_color = vec3(0.012, 0.075, 0.10);
uniform vec3 shallow : source_color = vec3(0.10, 0.36, 0.36);
uniform vec3 bed : source_color = vec3(0.62, 0.51, 0.36);
varying vec3 world;
varying float crest;
const vec2 ORIGIN = vec2(-1500.0, -3400.0);

float land(vec2 p) {
	vec2 uv = ((p - ORIGIN) / 2.0 + 0.5) / 2048.0;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) return -60.0;
	return textureLod(height_tex, uv, 0.0).r * 2.0;
}
float calm(float depth) { return smoothstep(-0.2, 7.0, depth); }

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = 0.0;
	for (int i = 0; i < 8; i++) {
		float k = TAU / waves[i].w;
		h += waves[i].z * sin(k * dot(world.xz, waves[i].xy) - sqrt(9.81 * k) * time) * smoothstep(waves[i].w * 0.5, waves[i].w * 0.12, UV.x);
	}
	h *= swell;
	crest = h;
	world.y = h * calm(-land(world.xz));
	VERTEX.y = world.y;
}

void fragment() {
	vec2 p = world.xz;
	float dist = length(VERTEX);
	float depth = world.y - land(p);
	if (depth < -0.6) discard;
	vec2 slope = vec2(0.0);
	float pix = max(fwidth(p.x), fwidth(p.y));
	for (int i = 0; i < 8; i++) {
		float k = TAU / waves[i].w;
		slope += waves[i].xy * waves[i].z * k * cos(k * dot(p, waves[i].xy) - sqrt(9.81 * k) * time) * smoothstep(waves[i].w * 0.4, waves[i].w * 0.1, pix);
	}
	float gust = texture(noise_tex, (p - vec2(0.9, 0.35) * time * 2.0) / 420.0).r;
	float patchy = texture(noise_tex, p.yx / 137.0 + time * 0.004).r;
	slope *= swell * calm(depth) * mix(0.35, 1.5, patchy) * mix(0.7, 1.2, gust);   // uneven sea, so no weave shows from far away
	vec2 w1 = vec2(0.9, 0.35) * time, w2 = vec2(0.5, -0.7) * time;
	vec2 r1 = texture(ripple_tex, (p - w1 * 1.1) / 11.0).xy * 2.0 - 1.0;
	vec2 r2 = texture(ripple_tex, (p.yx - w2 * 0.9) / 4.3 + 0.37).xy * 2.0 - 1.0;
	vec2 r3 = texture(ripple_tex, (p - w1 * 3.0) / 71.0).xy * 2.0 - 1.0;
	vec2 ripple = (r1 * 0.5 + r2.yx * 0.35 + r3 * 0.8) * mix(0.14, 0.42, gust);
	vec3 n = normalize(vec3(-slope.x + ripple.x, 1.0, -slope.y + ripple.y));

	float d = max(depth, 0.0);
	vec3 through = exp(-d * vec3(0.55, 0.16, 0.13));
	vec3 water = mix(deep, shallow, exp(-d * 0.16));
	vec3 c = mix(water, bed * 0.55, through * 0.9);

	float lace = texture(noise_tex, (p + vec2(time * 0.6, 0.0)) / 6.5).r;
	float lace2 = texture(noise_tex, (p.yx - vec2(0.0, time * 0.45)) / 2.1).r;
	float tex = lace * 0.6 + lace2 * 0.5;
	float swash = texture(noise_tex, p / 60.0).r;
	// breakers roll in along lines of equal depth, about one every 7 s
	float phase = fract(d * 0.36 + time / 7.0 + swash * 1.4);
	float line = smoothstep(0.55, 0.97, phase) * smoothstep(1.0, 0.985, phase);
	float breaker = line * smoothstep(3.2, 1.2, d) * smoothstep(0.02, 0.2, d);
	float edge = smoothstep(0.42, 0.05, d + (tex - 0.55) * 0.3 + 0.10 * sin(time * 0.9 + swash * 9.0));
	float cap = smoothstep(0.52, 0.95, crest + (tex - 0.5) * 0.9) * smoothstep(0.45, 0.62, gust) * calm(depth);
	float foam = clamp(max(max(breaker * 1.5, edge), cap * 0.7) * smoothstep(0.50, 0.74, tex + max(breaker, edge) * 0.17), 0.0, 1.0);
	foam *= mix(1.0, 0.6, smoothstep(200.0, 1500.0, dist));

	ALBEDO = mix(c, vec3(0.86, 0.88, 0.88), foam);
	SPECULAR = mix(0.5, 0.2, foam);
	float blur = smoothstep(20.0, 1800.0, dist);
	ROUGHNESS = mix(mix(0.10, 0.30, sqrt(blur)), 0.9, foam);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(n, vec3(0.0, 1.0, 0.0), blur * 0.55)), 0.0)).xyz);
	// light that comes through the thin top of a wave
	EMISSION = shallow * 0.05 * smoothstep(0.1, 0.9, crest) * calm(depth);
}
