shader_type spatial;
// A plain bend marker: white arrows on black, on the +Z face only. way: 1 points right, -1 left (as the driver sees it).
uniform float way = 1.0;
varying vec3 at;
varying vec3 side;
void vertex() { at = VERTEX; side = NORMAL; }
void fragment() {
	vec2 p = at.xy / 0.62;
	float v = p.x * way + abs(p.y) * 0.9;
	float a = fwidth(v) + 0.002;
	float arrow = smoothstep(-0.16 - a, -0.16 + a, v) * (1.0 - smoothstep(0.16 - a, 0.16 + a, v));
	float frame = step(max(abs(p.x), abs(p.y)), 0.46);
	float front = step(0.5, side.z);
	ALBEDO = mix(vec3(0.33), mix(vec3(0.55), mix(vec3(0.02), vec3(0.75), arrow), frame), front);
	ROUGHNESS = mix(0.5, 0.35, front);
	METALLIC = mix(0.6, 0.0, front);
}
