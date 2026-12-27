#[compute]
#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D from;
layout(rgba16f, set = 0, binding = 1) uniform restrict writeonly image2D to;
layout(push_constant, std430) uniform Push { vec2 size; vec2 pad; } p;
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (all(lessThan(at, ivec2(p.size)))) imageStore(to, at, texelFetch(from, at, 0));
}
