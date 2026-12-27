#[compute]
#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D ao_tex;
layout(rgba16f, set = 0, binding = 1) uniform image2D color;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(push_constant) uniform Push { vec4 lens; vec2 size; float strength; float pad; } pc;
void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (px.x >= int(pc.size.x) || px.y >= int(pc.size.y)) return;
	float d = texelFetch(depth_tex, px, 0).r;
	if (d <= 0.0) return;   // sky
	float z = abs(pc.lens.y / (d + pc.lens.x));
	ivec2 base = (px - 1) / 2, last = textureSize(ao_tex, 0) - 1;
	float sum = 0.0, weight = 0.0;
	for (int y = 0; y < 2; y++) for (int x = 0; x < 2; x++) {
		vec2 s = texelFetch(ao_tex, clamp(base + ivec2(x, y), ivec2(0), last), 0).rg;
		float w = exp(-abs(s.g - z) / (0.02 * z + 0.02)) + 1e-4;
		sum += s.r * w;
		weight += w;
	}
	float ao = mix(1.0, sum / weight, pc.strength * smoothstep(90.0, 50.0, z));
	vec4 c = imageLoad(color, px);
	// bright, sunlit surfaces lose less: occlusion hides sky light, not the sun
	float lit = clamp(dot(c.rgb, vec3(0.2126, 0.7152, 0.0722)) - 0.6, 0.0, 1.0);
	c.rgb *= mix(ao, 1.0, lit * 0.5);
	imageStore(color, px, c);
}
