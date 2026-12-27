shader_type spatial;
render_mode cull_disabled;
#include "res://weather/weather.gdshaderinc"
// A far tree: one picture out of eight, chosen by where the camera stands. The pictures hold colour and surface direction.
uniform sampler2D color_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_disable;
uniform float begin = 130.0;
uniform float size = 6.0;
uniform float glow = 1.0;
varying flat float frame;
varying flat float yaw_c;
varying flat float yaw_s;
varying float away;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	away = length(to);
	to = normalize(vec3(to.x, 0.0, to.z) + vec3(0.0001, 0.0, 0.0));
	float s = length(MODEL_MATRIX[1].xyz);
	vec3 ax = normalize(MODEL_MATRIX[0].xyz);
	float yaw = atan(-ax.z, ax.x);
	yaw_c = cos(yaw); yaw_s = sin(yaw);
	float a = atan(to.x, to.z) - yaw;
	float pick = fract(a / TAU) * 8.0 + fract(at.x * 3.7) - 0.5;
	frame = mod(floor(pick + 0.5), 8.0);
	vec3 right = vec3(to.z, 0.0, -to.x);
	vec3 w = at + right * VERTEX.x * s + vec3(0.0, 1.0, 0.0) * VERTEX.y * s;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(to, 0.0)).xyz);
}
void fragment() {
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (grain < smoothstep(begin, begin * 0.85, away)) discard;   // the mirror image of the real tree's fade
	vec2 uv = (UV + vec2(mod(frame, 4.0), floor(frame / 4.0))) / vec2(4.0, 2.0);
	vec4 c = texture(color_tex, uv);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	vec3 n = texture(normal_tex, uv).rgb * 2.0 - 1.0;
	n = vec3(n.x * yaw_c + n.z * yaw_s, n.y, -n.x * yaw_s + n.z * yaw_c);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n), 0.0)).xyz);
	ALBEDO = mix(c.rgb, DUST_COLOR * 0.8, weather_dust * 0.35) * mix(1.0, 0.70, weather_wet);
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	BACKLIGHT = c.rgb * vec3(0.95, 1.0, 0.45) * 0.6 * glow;
}
