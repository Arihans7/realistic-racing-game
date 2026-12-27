shader_type spatial;
#include "res://weather/weather.gdshaderinc"
// Natural ground from a scanned texture. Two scales and a rotated copy are mixed so tiling does not show.
uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float tile = 3.0;
uniform vec3 tint : source_color = vec3(1.0);
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	vec2 a = p / tile;
	vec2 b = mat2(vec2(0.79, 0.61), vec2(-0.61, 0.79)) * p / (tile * 2.7);
	float n = texture(noise_tex, p / 23.0).r;
	float m = texture(noise_tex, p / 210.0).r;
	float k = smoothstep(0.38, 0.62, n);
	ALBEDO = mix(texture(color_tex, a).rgb, texture(color_tex, b).rgb, k) * tint * mix(0.65, 1.3, m) * mix(0.85, 1.12, n);
	vec3 arm = mix(texture(arm_tex, a).rgb, texture(arm_tex, b).rgb, k);
	ALBEDO = mix(ALBEDO, DUST_COLOR * mix(0.8, 1.15, n), weather_dust * smoothstep(0.35, 0.65, m * 0.5 + n * 0.5) * 0.65);
	ALBEDO *= mix(1.0, 0.55, weather_wet);
	AO = arm.r;
	ROUGHNESS = arm.g * mix(1.0, 0.55, weather_wet * smoothstep(0.3, 0.7, n));
	SPECULAR = mix(0.3, 0.5, weather_wet);
	NORMAL_MAP = mix(texture(normal_tex, a).rgb, texture(normal_tex, b).rgb, k);
}
