#[compute]
#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D src;
layout(rg16f, set = 0, binding = 1) uniform writeonly image2D result;
layout(push_constant) uniform Push { vec2 size; vec2 pad; } pc;
void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	ivec2 last = ivec2(pc.size) - 1;
	if (px.x > last.x || px.y > last.y) return;
	vec2 here = texelFetch(src, px, 0).rg;
	float sum = 0.0, weight = 0.0;
	for (int y = -2; y <= 1; y++) for (int x = -2; x <= 1; x++) {
		vec2 s = texelFetch(src, clamp(px + ivec2(x, y), ivec2(0), last), 0).rg;
		float w = exp(-abs(s.g - here.g) / (0.03 * here.g + 0.02));
		sum += s.r * w;
		weight += w;
	}
	imageStore(result, px, vec4(sum / max(weight, 1e-4), here.g, 0.0, 0.0));
}
