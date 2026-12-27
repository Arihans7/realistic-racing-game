// What rain and dust do to surfaces. The four numbers come from weather/weather.gd.
global uniform float weather_wet;
global uniform float weather_rain;
global uniform float weather_dust;
global uniform float weather_wind;
global uniform float cloud_time;
const vec3 DUST_COLOR = vec3(0.45, 0.34, 0.225);

vec2 hash22(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// Rings where drops fall on water: the surface slope, p in metres.
vec2 drop_rings(vec2 p) {
	vec2 slope = vec2(0.0);
	for (int k = 0; k < 2; k++) {
		vec2 q = p * (k == 0 ? 3.1 : 4.7) + float(k) * 17.3;
		vec2 cell = floor(q);
		float beat = cloud_time * 1.7 + hash22(cell + 5.1).x;
		vec2 h = hash22(cell + floor(beat) * 0.37);
		float age = fract(beat);
		vec2 d = fract(q) - 0.5 - (h - 0.5) * 0.45;
		float far = length(d), ring = far - age * 0.30;
		slope += d / max(far, 0.02) * sin(ring * 62.0) * smoothstep(0.075, 0.0, abs(ring)) * (1.0 - age);
	}
	return slope;
}

// Standing water on tarmac, 0 to 1: in the wheel tracks of both lanes and in hollows. at: metres across and along; big, mid: the road's own noise.
float road_puddle(vec2 at, float big, float mid, float wet) {
	float track = exp(-pow((abs(abs(at.x) - 3.0) - 0.82) / 0.42, 2.0));
	float low = mid * 0.55 + big * 0.55 + track * 0.13 + smoothstep(3.6, 5.6, abs(at.x)) * 0.07;
	return smoothstep(0.0, 0.17, low - mix(0.95, 0.62, wet)) * step(0.01, wet);
}

// Beads of water on paint and glass, p in metres on the body: xyz bends the normal, w is how much is covered.
vec4 beads(vec3 p, float size) {
	vec3 q = p / size, cell = floor(q);
	vec3 h = vec3(hash22(cell.xy + cell.z * 7.7), hash22(cell.yz + cell.x * 3.3).x);
	vec3 d = fract(q) - 0.5 - (h - 0.5) * 0.4;
	float r = mix(0.14, 0.36, h.x * h.z), far = length(d);
	float in_it = smoothstep(r, r * 0.8, far) * step(0.35, h.y);
	return vec4(d / r * in_it, in_it);
}
