#[compute]
#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D depth_tex;
layout(rgba16f, set = 0, binding = 1) uniform image2D color;
layout(push_constant) uniform Push { vec4 lens; vec4 sun_cam_y; vec4 up_thick; vec4 warm_w; vec4 cool_h; vec4 haze; vec4 more; } pc;
// light lost along a ray through air that thins out with height
float path(float y0, float dy, float dist, float scale) {
	float k = dy / scale;
	float f = abs(k * dist) < 1e-3 ? dist : (1.0 - exp(-k * dist)) / k;
	return exp(-y0 / scale) * f;
}
void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	vec2 size = vec2(pc.warm_w.w, pc.cool_h.w);
	if (px.x >= int(size.x) || px.y >= int(size.y)) return;
	float d = texelFetch(depth_tex, px, 0).r;
	if (d <= 0.0) return;   // the sky already contains its air
	float z = abs(pc.lens.y / (d + pc.lens.x));
	vec2 ndc = (vec2(px) + 0.5) / size * 2.0 - 1.0;
	vec3 v = vec3(ndc.x * pc.lens.z, -ndc.y * pc.lens.w, -1.0) * z;
	float dist = length(v);
	vec3 dir = v / dist;
	float dy = dot(dir, pc.up_thick.xyz), mu = dot(dir, pc.sun_cam_y.xyz), y0 = pc.sun_cam_y.w;
	float air = path(y0, dy, dist, 1800.0) * pc.up_thick.w;
	float mist = path(y0, dy, dist, 140.0) * pc.up_thick.w;
	vec3 lost = vec3(5.8, 13.5, 33.1) * 1e-6 * 3.2 * air + vec3(5.2e-5) * mist + vec3(2.4e-5) * air;
	vec3 keep = exp(-lost);
	float forward = 0.18 + 0.55 * pow(max(mu, 0.0), 3.0) + 1.3 * pow(max(mu, 0.0), 24.0);
	vec3 scattered = pc.cool_h.rgb * 0.75 + pc.warm_w.rgb * forward;
	vec4 c = imageLoad(color, px);
	c.rgb = min(c.rgb, vec3(120.0)) * keep + scattered * (1.0 - keep);   // brighter values break FSR 2 into black specks
	if (pc.haze.w > 0.0) {   // rain or dust: thick near the ground, the same colour as the veil in sky.gdshader
		float clear = exp(-path(y0, dy, dist, 300.0) * pc.haze.w);
		c.rgb = c.rgb * clear + pc.haze.rgb * (1.0 + pc.more.x * pow(max(mu, 0.0), 4.0)) * (1.0 - clear);
	}
	imageStore(color, px, c);
}
