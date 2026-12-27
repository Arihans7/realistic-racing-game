shader_type sky;
render_mode use_quarter_res_pass;
// The sky photo, cleaned up, with real volumes of cloud in front of it. Clouds are marched at quarter resolution;
// the grain this leaves is smoothed over time by FSR 2.
uniform sampler2D panorama : filter_linear, source_color, hint_default_black, repeat_enable;
uniform sampler3D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D panorama_b : filter_linear, source_color, hint_default_black, repeat_enable;   // the next weather's sky
uniform float turn = 0.0;
uniform float turn_b = 0.0;
uniform float energy = 1.0;
uniform float energy_b = 1.0;
uniform float blend = 0.0;
uniform float limit = 60.0;
uniform vec3 sun_dir = vec3(0.0, 0.1, -1.0);
uniform vec3 sun_color : source_color = vec3(1.0, 0.6, 0.35);
uniform vec3 cool = vec3(0.62, 0.80, 1.05);
uniform vec3 warm = vec3(1.12, 0.806, 0.504);
uniform vec4 murk = vec4(0.7, 0.7, 0.7, 0.0);   // colour, and how thick per metre
uniform float murk_glow = 0.0;
uniform float cover = 0.45;
uniform bool clouds = true;
global uniform float cloud_time;
const float LOW = 1300.0;
const float HIGH = 2500.0;
const float EARTH = 640000.0;   // smaller than the real one, so distant clouds sink to the horizon sooner

vec3 photo(vec3 d) {
	float a = atan(d.x, -d.z), v = acos(clamp(d.y, -1.0, 1.0)) / PI;
	vec3 c = min(textureLod(panorama, vec2(fract((a + turn) / TAU), v), 0.0).rgb, vec3(limit)) * energy;
	if (blend > 0.0) c = mix(c, min(textureLod(panorama_b, vec2(fract((a + turn_b) / TAU), v), 0.0).rgb, vec3(limit)) * energy_b, blend);
	float s = max(dot(d, sun_dir), 0.0);
	float low = exp(-max(d.y, 0.0) * 7.0);
	c *= mix(cool, warm, clamp(low * (0.35 + 0.75 * s * s), 0.0, 1.0));
	return c;
}

float density(vec3 p, float h, bool fine) {
	vec3 q = p + vec3(cloud_time * 9.0, 0.0, cloud_time * 4.0);
	float big = textureLod(cloud_noise, q / 21000.0, 0.0).r;
	float shape = textureLod(cloud_noise, q / 5200.0, 0.0).r;
	float profile = smoothstep(0.0, 0.12, h) * smoothstep(1.0, 0.35, h);
	float d = shape * 0.75 + big * 0.5 - (1.02 - cover);
	d = d * profile - (1.0 - profile) * 0.08;
	if (d <= 0.0) return 0.0;
	if (fine) d -= (1.0 - textureLod(cloud_noise, q / 1100.0 + 0.3, 0.0).g) * 0.26 * (1.0 - clamp(d * 1.8, 0.0, 1.0));
	return clamp(d * 4.2, 0.0, 1.0);
}

float shell(float y, float r) {   // distance along the view to a layer r above the ground
	float b = EARTH * y;
	return -b + sqrt(b * b + 2.0 * EARTH * r + r * r);
}

vec4 march(vec3 d, vec2 px) {
	if (d.y < 0.012) return vec4(0.0, 0.0, 0.0, 1.0);
	float a = shell(d.y, LOW), b = min(shell(d.y, HIGH), 42000.0);
	if (a > 38000.0) return vec4(0.0, 0.0, 0.0, 1.0);
	const int STEPS = 36;
	float step_m = min((b - a) / float(STEPS), 420.0);
	float t = a + step_m * fract(52.9829189 * fract(dot(px + fract(cloud_time * 7.3) * 61.0, vec2(0.06711056, 0.00583715))));
	float mu = dot(d, sun_dir);
	float phase = mix(0.35, 1.0, 0.5) * (0.30 + 0.9 * pow(max(mu, 0.0), 6.0) + 2.2 * pow(max(mu, 0.0), 60.0));
	vec3 sky_light = photo(normalize(vec3(-sun_dir.x, 0.9, -sun_dir.z))) * 0.75 + photo(vec3(0.0, 1.0, 0.0)) * 0.25;
	vec3 sum = vec3(0.0);
	float seen = 1.0, mean = 0.0, weight = 0.0;
	for (int i = 0; i < STEPS && seen > 0.03; i++) {
		vec3 p = d * t;
		float alt = p.y + dot(p.xz, p.xz) / (2.0 * EARTH);
		float h = (alt - LOW) / (HIGH - LOW);
		float q = h > 0.0 && h < 1.0 ? density(p, h, true) : 0.0;
		if (q > 0.0) {
			float shade = 0.0;
			for (int k = 1; k <= 3; k++) {
				vec3 s = p + sun_dir * float(k * k) * 75.0;
				float sh = (s.y + dot(s.xz, s.xz) / (2.0 * EARTH) - LOW) / (HIGH - LOW);
				shade += density(s, clamp(sh, 0.0, 1.0), false) * float(2 * k - 1) * 75.0;
			}
			float beam = exp(-shade * 0.011) + 0.22 * exp(-shade * 0.0025);
			float powder = 1.0 - exp(-q * 7.0);
			vec3 light = sun_color * 9.0 * beam * phase * mix(1.0, powder, 0.5) + sky_light * mix(0.45, 1.0, h);
			float block = exp(-q * step_m * 0.0085);
			sum += light * (1.0 - block) * seen;
			mean += t * (1.0 - block) * seen;
			weight += (1.0 - block) * seen;
			seen *= block;
		}
		t += step_m;
	}
	float haze = weight > 0.0 ? 1.0 - exp(-(mean / weight) / 17000.0) : 0.0;
	sum = mix(sum, photo(normalize(vec3(d.x, max(d.y, 0.02), d.z))) * (1.0 - seen), haze);
	return vec4(sum * mix(energy, energy_b, blend), seen);
}

// rain or dust between the eye and the sky, as thick as in front of the far land
vec3 veiled(vec3 c, vec3 d) {
	float clear = exp(-murk.a * 300.0 / max(d.y, 0.004));
	return mix(murk.rgb * (1.0 + murk_glow * pow(max(dot(d, sun_dir), 0.0), 4.0)), c, clear);
}

void sky() {
	if (AT_QUARTER_RES_PASS) {
		vec4 c = clouds ? march(EYEDIR, FRAGCOORD.xy) : vec4(0.0, 0.0, 0.0, 1.0);
		COLOR = c.rgb;
		ALPHA = c.a;
	} else {
		vec3 c = photo(EYEDIR);
		if (AT_CUBEMAP_PASS) {
			COLOR = veiled(min(c, vec3(12.0)), EYEDIR);   // the sun lamp gives the direct light; reflections need only the glow
		} else {
			vec4 q = QUARTER_RES_COLOR;
			COLOR = veiled(c * q.a + q.rgb, EYEDIR);
		}
	}
}
