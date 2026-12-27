shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// Little crowns where drops hit the road around the camera. They stand on the plane the car stands on, only as wide as the tarmac.
#include "res://weather/weather.gdshaderinc"
uniform float box = 26.0;
uniform vec3 plane_at;
uniform vec3 plane_up = vec3(0.0, 1.0, 0.0);
uniform vec3 road_at;
uniform vec3 road_right = vec3(1.0, 0.0, 0.0);
uniform float half_width = 5.7;
uniform vec4 color : source_color = vec4(0.8, 0.85, 0.9, 0.5);
uniform float amount = 1.0;
uniform mat4 car_inverse;
uniform vec3 car_half;
varying float fade;
void vertex() {
	vec3 eye = CAMERA_POSITION_WORLD;
	float beat = cloud_time * mix(5.0, 8.0, VERTEX.y) + VERTEX.x * 9.0;
	vec2 spot = hash22(VERTEX.xz * 311.7 + floor(beat) * 0.731);
	vec2 rel = mod(spot * box - eye.xz + box * 0.5, box) - box * 0.5;
	vec3 at = vec3(eye.x + rel.x, 0.0, eye.z + rel.y);
	at.y = plane_at.y - dot(at.xz - plane_at.xz, plane_up.xz) / max(plane_up.y, 0.3);
	float age = fract(beat);
	float dist = length(at - eye);
	fade = (1.0 - age) * (1.0 - smoothstep(box * 0.30, box * 0.5, length(rel))) * step(VERTEX.y, amount);
	if (abs(dot(at - road_at, road_right)) > half_width) fade = 0.0;
	vec3 in_car = abs((car_inverse * vec4(at, 1.0)).xyz) - car_half;
	if (max(in_car.x, in_car.z) < 0.0) fade = 0.0;
	float tall = mix(0.012, 0.045, VERTEX.z) * sqrt(age + 0.05) * (1.4 - age);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), eye - at));
	vec3 p = at + vec3(0.0, UV.y * tall, 0.0) + side * (UV.x - 0.5) * max(mix(0.015, 0.05, age), dist * 0.0022);
	VERTEX = fade > 0.001 ? (VIEW_MATRIX * vec4(p, 1.0)).xyz : vec3(0.0, 0.0, 10.0);
}
void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	ALBEDO = color.rgb;
	ALPHA = color.a * fade * smoothstep(1.0, 0.2, UV.y) * mix(0.45, 1.0, smoothstep(0.3, 0.9, x));
}
