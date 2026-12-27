#[compute]
#version 450
// How much of the sky each point cannot see. Output: visibility, distance from the camera.
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D depth_tex;
layout(rg16f, set = 0, binding = 1) uniform writeonly image2D result;
layout(push_constant) uniform Push { vec4 lens; vec2 size; float radius; float frame; } pc;

float view_z(vec2 uv) {
	float d = textureLod(depth_tex, uv, 0.0).r;   // reversed: 1 near, 0 far
	return pc.lens.y / (max(d, 1e-7) + pc.lens.x);
}
vec3 view_pos(vec2 uv) {
	// use the exact centre of the depth pixel that is read, or flat ground gets stripes
	vec2 full = vec2(textureSize(depth_tex, 0));
	uv = (floor(clamp(uv, 0.0, 0.99999) * full) + 0.5) / full;
	float dist = abs(view_z(uv));
	return vec3((uv * 2.0 - 1.0) * pc.lens.zw * dist, dist);
}
void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (px.x >= int(pc.size.x) || px.y >= int(pc.size.y)) return;
	vec2 texel = 1.0 / pc.size;
	vec2 uv = (vec2(px) + 0.5) * texel;
	vec3 p = view_pos(uv);
	if (p.z > 90.0) { imageStore(result, px, vec4(1.0, p.z, 0.0, 0.0)); return; }
	// surface direction from the nearer neighbour on each side, so edges stay clean
	vec3 r = view_pos(uv + vec2(texel.x, 0.0)) - p, l = p - view_pos(uv - vec2(texel.x, 0.0));
	vec3 d = view_pos(uv + vec2(0.0, texel.y)) - p, u = p - view_pos(uv - vec2(0.0, texel.y));
	vec3 dx = abs(r.z) < abs(l.z) ? r : l, dy = abs(d.z) < abs(u.z) ? d : u;
	vec3 n = normalize(cross(dy, dx));
	if (dot(n, p) > 0.0) n = -n;
	float reach = min(pc.radius / (p.z * pc.lens.w) * 0.5, 0.18);   // share of the screen height
	vec2 aspect = vec2(pc.size.y / pc.size.x, 1.0);
	float noise = fract(52.9829189 * fract(dot(vec2(px) + 5.588238 * mod(pc.frame, 8.0), vec2(0.06711056, 0.00583715))));
	float sum = 0.0;
	const int N = 10;
	for (int i = 0; i < N; i++) {
		float t = (float(i) + noise) / float(N);
		float a = (float(i) * 2.399963 + noise * 6.2831853);
		vec2 q = uv + vec2(cos(a), sin(a)) * aspect * max(reach * t, texel.y * 1.5);
		if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) continue;
		vec3 v = view_pos(q) - p;
		float vv = dot(v, v);
		float fall = max(0.0, 1.0 - vv / (pc.radius * pc.radius));
		sum += max(0.0, dot(v, n) / sqrt(vv + 1e-5) - 0.08 - 0.0015 * p.z) * fall;
	}
	float open = clamp(1.0 - sum * 2.6 / float(N), 0.0, 1.0);
	imageStore(result, px, vec4(open, p.z, 0.0, 0.0));
}
