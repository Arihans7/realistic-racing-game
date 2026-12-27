shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// Wide soft clouds of dust that the wind drives over the ground.
uniform vec3 box = vec3(110.0, 1.0, 110.0);
uniform vec3 drift;
uniform vec3 way = vec3(1.0, 0.0, 0.0);
uniform float ground = 0.0;
uniform vec4 color : source_color = vec4(0.62, 0.42, 0.25, 0.16);
uniform float amount = 1.0;
uniform sampler2D puff_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
varying float fade;
void vertex() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 w = VERTEX * box + drift * mix(0.7, 1.0, 1.0);
	vec2 rel = mod(w.xz - eye.xz + box.xz * 0.5, box.xz) - box.xz * 0.5;
	float size = mix(5.0, 13.0, fract(VERTEX.y * 7.3));
	vec3 at = vec3(eye.x + rel.x, ground + size * 0.16, eye.z + rel.y);
	float dist = length(rel);
	fade = smoothstep(4.0, 16.0, dist) * (1.0 - smoothstep(box.x * 0.34, box.x * 0.5, dist)) * step(VERTEX.y, amount);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), eye - at));
	vec3 p = at + side * (UV.x - 0.5) * size * 2.2 + vec3(0.0, (0.5 - UV.y) * size * 0.75, 0.0);
	VERTEX = fade > 0.001 ? (VIEW_MATRIX * vec4(p, 1.0)).xyz : vec3(0.0, 0.0, 10.0);
}
void fragment() {
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	ALBEDO = color.rgb;
	ALPHA = color.a * fade * texture(puff_tex, UV).a * clamp(gap / 2.5, 0.0, 1.0);
}
