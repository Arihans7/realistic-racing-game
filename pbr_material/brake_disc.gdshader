shader_type spatial;
// Drilled steel disc; heat is in degrees and glows from about 480 on, dark red to orange.
uniform float heat = 20.0;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float r = length(at.yz);
	float a = atan(at.z, at.y);
	float ring = smoothstep(0.115, 0.125, r);
	vec2 hole = vec2(fract(a * 36.0 / TAU + r * 22.0) - 0.5, fract(r * 38.0) - 0.5);
	float open = ring * smoothstep(0.24, 0.17, length(hole)) * (1.0 - smoothstep(0.0015, 0.005, fwidth(r)));
	float groove = 0.5 + 0.5 * sin(r * 2600.0) * (1.0 - smoothstep(0.0004, 0.0012, fwidth(r)));
	ALBEDO = mix(mix(vec3(0.08), vec3(0.26, 0.255, 0.25) * (0.9 + 0.1 * groove), ring), vec3(0.01), open);
	METALLIC = 0.9;
	ROUGHNESS = mix(0.55, 0.32, ring);
	float hot = clamp((heat - 480.0) / 420.0, 0.0, 1.0) * ring * (1.0 - open) * smoothstep(0.10, 0.17, r);
	EMISSION = mix(vec3(0.6, 0.010, 0.0), vec3(1.0, 0.13, 0.006), hot) * hot * 2.6;
}
