shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float seed = 0.0;
void vertex() {   // turns round its own length to face the camera
	vec3 along = normalize(MODEL_MATRIX[1].xyz);
	vec3 to = normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	vec3 side = normalize(cross(along, to) + vec3(0.0001));
	vec3 w = MODEL_MATRIX[3].xyz + (along * VERTEX.y + side * VERTEX.x) * length(MODEL_MATRIX[1].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() {
	float y = 1.0 - UV.y;
	float x = (UV.x - 0.5) * 2.0 + sin(y * 9.0 + seed * 40.0) * 0.15 * y;
	float body = smoothstep(1.0, 0.0, abs(x) / (0.75 * (1.0 - y) * (0.5 + y * 1.8) + 0.02)) * smoothstep(0.0, 0.08, y);
	vec3 c = mix(vec3(0.25, 0.45, 1.0), vec3(1.0, 0.42, 0.10), smoothstep(0.1, 0.5, y + seed * 0.2));
	ALBEDO = c * body * 9.0;
}
