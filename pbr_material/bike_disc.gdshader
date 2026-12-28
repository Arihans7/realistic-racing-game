shader_type spatial;
render_mode cull_disabled;
// A motorbike's brake disc on a mesh that is only a round plate: a drilled steel ring, floating on a black carrier with open arms.
uniform float outer = 0.160;      // metres
uniform float band = 0.036;       // width of the ring
uniform float glow = 0.0;
varying vec3 at;
void vertex() { at = VERTEX; }
float hash(float n) { return fract(sin(n * 91.345) * 47453.5453); }
void fragment() {
	float r = length(at.yz), turn = atan(at.z, at.y);
	float ring = outer - band;
	float fw = max(fwidth(r), 0.0001);
	const float ARMS = 10.0;
	float arm = abs(fract(turn / TAU * ARMS + (r - 0.05) * 1.6) - 0.5) / ARMS * TAU * r;      // metres from the middle of an arm
	bool steel = r > ring;
	if (!steel) {
		float hub = outer * 0.42;
		if (r > hub && r < ring - 0.004 && arm > 0.0065) discard;
		if (r < outer * 0.20) discard;
	}
	float edge = outer - 0.0016 * (0.5 + 0.5 * cos(turn * 36.0));      // faintly waved
	if (r > edge) discard;
	// holes on slanting rows
	float dark = 0.0;
	for (int k = 0; k < 4; k++) {
		float row = ring + band * (0.20 + 0.20 * float(k));
		float n = 30.0, a = fract(turn / TAU * n + float(k) * 0.27) - 0.5;
		dark = max(dark, 1.0 - smoothstep(0.0027 - fw, 0.0027 + fw, length(vec2(a / n * TAU * row, r - row))));
	}
	dark *= steel ? 1.0 : 0.0;
	float groove = hash(floor(r * 2600.0)) * (1.0 - smoothstep(0.0002, 0.0008, fw));      // fine circles from the pads
	float bobbin = steel ? 0.0 : 1.0 - smoothstep(0.0052 - fw, 0.0052 + fw, length(vec2(arm, r - ring + 0.002)));
	ALBEDO = steel ? vec3(0.50, 0.49, 0.475) * (0.86 + 0.18 * groove) : mix(vec3(0.016), vec3(0.42, 0.41, 0.40), bobbin);
	ALBEDO = mix(ALBEDO, vec3(0.012), dark);
	METALLIC = steel ? 1.0 - dark : mix(0.5, 1.0, bobbin);
	ROUGHNESS = steel ? mix(0.24 + 0.14 * groove, 0.9, dark) : mix(0.42, 0.25, bobbin);
	if (steel) {      // turned metal shines in rays, not in a spot
		ANISOTROPY = 0.7;
		vec3 round_it = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, -sin(turn), cos(turn), 0.0)).xyz);
		TANGENT = round_it;
		BINORMAL = normalize(cross(NORMAL, round_it));
	}
	EMISSION = steel ? vec3(1.0, 0.18, 0.02) * glow * (1.0 - 0.6 * dark) : vec3(0.0);
}
