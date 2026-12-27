shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// Drops of rain or grains of sand in a box around the camera. Each quad holds one: VERTEX is its fixed random place in the box
// (0 to 1), UV its corner. The box wraps round, so the pattern stands still in the world while the camera drives through it.
uniform vec3 box = vec3(26.0, 16.0, 26.0);
uniform vec3 drift;              // how far everything has fallen and blown, already wrapped to the box
uniform vec3 speed;              // of the drops, m/s
uniform vec3 eye_speed;          // of the camera
uniform float open_for = 0.012;  // seconds the shutter is open: how long the streaks are
uniform float width = 0.0016;
uniform vec4 color : source_color = vec4(0.7, 0.75, 0.8, 0.4);
uniform float amount = 1.0;
uniform float low = 0.0;         // 1: most of them near the ground
uniform mat4 car_inverse;        // nothing flies inside the car
uniform vec3 car_half;
uniform vec4 roof[15];
uniform int roofs = 0;
varying float shine;
varying float along;
varying float across;

void vertex() {
	vec3 seed = VERTEX;
	if (low > 0.0) seed.y = mix(seed.y, seed.y * seed.y * seed.y, low);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 w = seed * box + drift;
	if (low > 0.0) w.y = seed.y * box.y + eye.y - 1.6;
	vec3 rel = mod(w - eye + box * 0.5, box) - box * 0.5;
	if (low > 0.0) rel.y = seed.y * box.y - 1.7;
	vec3 at = eye + rel;
	vec3 streak = (speed * mix(0.85, 1.15, fract(seed.x * 71.3)) - eye_speed) * open_for;
	float dist = length(rel);
	float wide = max(width * mix(0.7, 1.4, fract(seed.z * 37.7)), dist * 0.0011);
	vec3 side = normalize(cross(streak, rel) + vec3(0.0, 0.0001, 0.0));
	vec3 p = at + streak * (UV.y - 0.5) + side * wide * (UV.x - 0.5) * 2.0;
	float seen = step(fract(seed.y * 91.7 + seed.x * 13.1), amount);
	vec3 edge = 1.0 - smoothstep(vec3(0.38), vec3(0.5), abs(rel) / box);
	shine = seen * edge.x * edge.y * edge.z * smoothstep(0.5, 1.4, dist) * clamp(width * 1.4 / wide, 0.38, 1.0);
	vec3 in_car = abs((car_inverse * vec4(at, 1.0)).xyz) - car_half;
	if (max(in_car.x, max(in_car.y, in_car.z)) < 0.15) shine = 0.0;
	for (int i = 0; i + 1 < roofs; i++) {
		vec3 a = roof[i].xyz, b = roof[i + 1].xyz - a;
		vec3 q = at - a;
		float t = dot(q, b) / dot(b, b);
		if (t >= 0.0 && t <= 1.0 && length((q - b * t).xz) < 7.6 && q.y - b.y * t < 9.0) shine = 0.0;
	}
	along = UV.y;
	across = UV.x;
	VERTEX = shine > 0.001 ? (VIEW_MATRIX * vec4(p, 1.0)).xyz : vec3(0.0, 0.0, 10.0);
}
void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a * shine * smoothstep(0.0, 0.3, along) * smoothstep(1.0, 0.7, along) * (1.0 - abs(across * 2.0 - 1.0) * 0.6);
}
