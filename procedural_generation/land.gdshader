shader_type spatial;
render_mode diffuse_burley;
#include "res://weather/weather.gdshaderinc"
// Island ground. Height, slope and ground kind come from baked maps; colour and fine relief from scans.
uniform bool displaced = true;
uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform sampler2D kind_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D slope_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_arm : filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_arm : filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_arm : filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_arm : filter_linear_mipmap, repeat_enable;
varying vec3 world;
varying vec3 flat_normal;
const vec2 ORIGIN = vec2(-1500.0, -3400.0);

vec2 map_uv(vec2 p) { return ((p - ORIGIN) / 2.0 + 0.5) / 2048.0; }

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (displaced) {
		vec2 uv = map_uv(world.xz);
		world.y = textureLod(height_tex, uv, 0.0).r * 2.0 - UV.x * UV.y * 1.2;
		world.y -= textureLod(kind_tex, uv, 0.0).b * max(UV.y - 2.0, 0.0) * 0.12;   // coarse far grids stay under the road
		VERTEX.y = world.y;
		NORMAL = vec3(0.0, 1.0, 0.0);
	}
	flat_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

struct Layer { vec3 color; vec3 normal; vec3 arm; };
vec3 lean(vec3 n, vec3 t) { return normalize(vec3(n.x + t.x, n.y, n.z + t.y)); }

void fragment() {
	vec2 p = world.xz;
	vec2 dx = dFdx(p), dy = dFdy(p);
	vec3 wx = dFdx(world), wy = dFdy(world);
	vec4 kind;
	vec3 n;
	if (displaced) {
		vec2 uv = map_uv(p);
		kind = texture(kind_tex, uv);
		n = texture(slope_tex, uv).xzy * 2.0 - 1.0;
		n = normalize(vec3(n.x, n.y, n.z));
	} else {
		n = flat_normal;
		kind = vec4(smoothstep(0.55, 0.9, 1.0 - n.y + 0.2), 0.0, 0.3, 0.5);
	}
	float big = texture(noise_tex, p / 330.0).r;
	float mid = texture(noise_tex, p / 41.0).r;
	float fine = texture(noise_tex, p / 7.0).r;
	float rock = smoothstep(0.35, 0.65, kind.r + (mid - 0.5) * 0.5 + (fine - 0.5) * 0.25);
	float sand = smoothstep(0.35, 0.6, kind.g + (mid - 0.5) * 0.35 + (fine - 0.5) * 0.2) * (1.0 - rock);
	float dirt = smoothstep(0.52, 0.66, big * 0.45 + mid * 0.6 + kind.b * 0.12 + (fine - 0.5) * 0.25) * (1.0 - rock) * (1.0 - sand);
	float grass = max(0.0, 1.0 - rock - sand - dirt);
	vec3 color = vec3(0.0), arm = vec3(0.0), nn = vec3(0.0);
	if (grass > 0.02) {
		vec3 c = textureGrad(grass_color, p / 3.4, dx / 3.4, dy / 3.4).rgb;
		vec3 f = textureGrad(grass_color, p / 23.0, dx / 23.0, dy / 23.0).rgb;
		c = mix(c, f, 0.45) * mix(vec3(0.42, 0.62, 0.30), vec3(0.86, 0.92, 0.52), big) * mix(0.75, 1.15, kind.a);
		color += c * grass;
		arm += textureGrad(grass_arm, p / 3.4, dx / 3.4, dy / 3.4).rgb * grass;
		nn += lean(n, textureGrad(grass_normal, p / 3.4, dx / 3.4, dy / 3.4).rgb * 2.0 - 1.0) * grass;
	}
	if (dirt > 0.02) {
		vec3 c = textureGrad(dirt_color, p / 7.0, dx / 7.0, dy / 7.0).rgb;
		color += c * vec3(0.72, 0.84, 0.68) * mix(0.75, 1.1, mid) * dirt;
		arm += textureGrad(dirt_arm, p / 7.0, dx / 7.0, dy / 7.0).rgb * dirt;
		nn += lean(n, textureGrad(dirt_normal, p / 7.0, dx / 7.0, dy / 7.0).rgb * 2.0 - 1.0) * dirt;
	}
	if (sand > 0.02) {
		vec3 c = textureGrad(sand_color, p / 2.6, dx / 2.6, dy / 2.6).rgb;
		vec3 f = textureGrad(sand_color, p / 19.0, dx / 19.0, dy / 19.0).rgb;
		float wet = smoothstep(0.75, 0.15, world.y + (mid - 0.5) * 0.5);
		vec3 a = textureGrad(sand_arm, p / 2.6, dx / 2.6, dy / 2.6).rgb;
		a.g = mix(a.g, 0.22, wet);
		color += mix(c, f, 0.4) * mix(1.0, 0.42, wet) * sand;
		arm += a * sand;
		nn += lean(n, (textureGrad(sand_normal, p / 2.6, dx / 2.6, dy / 2.6).rgb * 2.0 - 1.0) * mix(1.0, 0.25, wet)) * sand;
	}
	if (rock > 0.02) {
		// project from the side the face looks to
		bool side_x = abs(n.x) > abs(n.z);
		vec2 q = side_x ? world.zy : world.xy;
		vec2 qx = side_x ? wx.zy : wx.xy, qy = side_x ? wy.zy : wy.xy;
		vec3 c = textureGrad(rock_color, q / 9.0, qx / 9.0, qy / 9.0).rgb;
		vec3 f = textureGrad(rock_color, q / 31.0 + 0.4, qx / 31.0, qy / 31.0).rgb;
		vec3 t = textureGrad(rock_normal, q / 9.0, qx / 9.0, qy / 9.0).rgb * 2.0 - 1.0;
		float tide = smoothstep(2.6, 0.4, world.y + (mid - 0.5) * 2.0);
		vec3 bent = side_x ? vec3(n.x, n.y + t.y, n.z + t.x) : vec3(n.x + t.x, n.y + t.y, n.z);
		vec3 a = textureGrad(rock_arm, q / 9.0, qx / 9.0, qy / 9.0).rgb;
		a.g = mix(a.g, 0.3, tide);
		c = mix(c, f, 0.4);
		c = mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, 0.16) * vec3(0.92, 0.95, 0.97);   // the scan is red rock, this coast is grey
		color += c * mix(0.8, 1.15, mid) * mix(1.0, 0.4, tide) * rock;
		arm += a * rock;
		nn += normalize(bent) * rock;
	}
	float lie = weather_dust * smoothstep(0.55, 0.95, n.y) * (1.0 - sand * 0.6) * smoothstep(0.25, 0.75, mid * 0.6 + fine * 0.4);
	color = mix(color, DUST_COLOR * mix(0.8, 1.15, fine), lie * 0.6);
	ALBEDO = color * mix(1.0, 0.58, weather_wet);
	AO = arm.r * mix(1.0, 0.75, kind.a * rock);
	ROUGHNESS = arm.g * mix(1.0, mix(0.72, 0.42, rock), weather_wet);
	SPECULAR = mix(0.35, 0.5, weather_wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nn), 0.0)).xyz);
}
