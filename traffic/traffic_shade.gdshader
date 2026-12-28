shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, blend_mix;
// The dark under a car, softest at its edge.
instance uniform vec2 half = vec2(1.3, 2.7);
varying vec2 at;
void vertex() { at = VERTEX.xz; }
void fragment() {
	vec2 q = abs(at) - (half - 0.95);
	float out_by = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	ALBEDO = vec3(0.0);
	ALPHA = 0.72 * smoothstep(0.62, -0.35, out_by) * (1.0 - smoothstep(150.0, 215.0, length(VERTEX)));
}
