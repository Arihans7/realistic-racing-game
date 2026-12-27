shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://weather/weather.gdshaderinc"
// Leaves: cut out, moving in the wind, and lit through from behind when the sun is low.
uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float sway = 0.05;
uniform float reach = 200.0;
uniform float glow = 1.0;
varying float away;
varying float shade;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = cloud_time;
	float gust = sin(dot(at.xz, vec2(0.05, 0.03)) - t * 0.9) * 0.5 + 0.7;
	float up = max(w.y - at.y, 0.0);
	vec3 push = vec3(sin(t * 1.7 + at.x), 0.0, cos(t * 1.3 + at.z)) * 0.5 + vec3(0.7, 0.0, 0.3);
	push += vec3(sin(t * 6.0 + w.x * 5.0), sin(t * 7.3 + w.z * 5.0), sin(t * 5.1 + w.y * 6.0)) * 0.25;
	w += push * sway * gust * min(up, 3.0) * weather_wind;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	away = distance(CAMERA_POSITION_WORLD, at);
	shade = fract(sin(dot(at.xz, vec2(12.9898, 78.233))) * 43758.5453);
}
void fragment() {
	vec4 c = texture(color_tex, UV);
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float fade = smoothstep(reach, reach * 0.85, away);
	if (fade < 0.999 && grain > fade) discard;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALBEDO = c.rgb * tint * mix(vec3(0.78, 0.86, 0.74), vec3(1.15, 1.04, 0.90), shade);
	if (!FRONT_FACING) NORMAL = -NORMAL;   // the crown's own direction counts, not which side of the leaf shows
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.5;
	ALBEDO = mix(ALBEDO, DUST_COLOR * 0.8, weather_dust * 0.35) * mix(1.0, 0.70, weather_wet);
	ROUGHNESS = mix(0.72, 0.38, weather_wet);
	SPECULAR = mix(0.25, 0.45, weather_wet);
	BACKLIGHT = c.rgb * vec3(0.95, 1.0, 0.45) * 0.85 * glow;
}
