#[compute]
#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D color_tex;
layout(set = 0, binding = 1) uniform sampler2D depth_tex;
layout(set = 0, binding = 2) uniform sampler2D motion_tex;
layout(rgba16f, set = 0, binding = 3) uniform restrict writeonly image2D result;
layout(push_constant, std430) uniform Push { mat4 move; vec2 size; float strength; float tick; } p;

// How far this pixel moved, in screen widths and heights. Things that do not move themselves are left out of the motion picture.
vec2 motion(vec2 uv, float d) {
	vec2 m = texture(motion_tex, uv).xy;
	if (m.x > -0.99 && m.y > -0.99) return m;
	vec4 q = p.move * vec4(uv * 2.0 - 1.0, max(d, 1e-7), 1.0);
	return q.w == 0.0 ? vec2(0.0) : (q.xy / q.w * 0.5 + 0.5) - uv;
}
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(p.size)))) return;
	vec2 uv = (vec2(at) + 0.5) / p.size;
	vec4 here = texelFetch(color_tex, at, 0);
	float d = texelFetch(depth_tex, at, 0).r;
	vec2 v = motion(uv, d) * p.strength;
	float px = length(v * p.size);
	if (px < 1.0) { imageStore(result, at, here); return; }
	v *= min(1.0, 0.035 * p.size.x / px);
	float grain = fract(52.9829189 * fract(dot(vec2(at) + p.tick * 5.588238, vec2(0.06711056, 0.00583715))));
	vec3 sum = min(here.rgb, vec3(60.0));
	float n = 1.0;
	const int STEPS = 18;
	for (int i = 0; i < STEPS; i++) {
		vec2 q = uv + v * ((float(i) + grain) / float(STEPS) - 0.5);
		if (any(lessThan(q, vec2(0.0))) || any(greaterThan(q, vec2(1.0)))) continue;
		float dq = texture(depth_tex, q).r;
		// something nearer that hardly moves (the player's car) must not smear into the background
		if (dq > d * 1.05 && length(motion(q, dq) * p.strength) < 0.4 * length(v)) continue;
		sum += min(texture(color_tex, q).rgb, vec3(60.0));
		n += 1.0;
	}
	imageStore(result, at, vec4(sum / n, here.a));
}
