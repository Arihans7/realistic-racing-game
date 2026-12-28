shader_type spatial;
render_mode cull_disabled;
#include "res://weather/weather.gdshaderinc"
// Every solid part of a traffic car in one go. UV.x: kind of surface + how rough, UV.y: baked shading, UV2: place in the lamp picture, COLOR: own colour.
uniform sampler2D lamps : source_color, filter_linear_mipmap_anisotropic;
instance uniform vec3 paint : source_color = vec3(0.5, 0.5, 0.5);
instance uniform vec4 lit = vec4(0.0);          // headlamps, brake lamps (tail lamps: 0.25), left and right indicators
instance uniform float dirt = 0.12;
varying flat float kind_rough;
varying vec3 at;
varying vec3 eye;

float patch(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash22(i.xy + i.z * 7.1).x, hash22(i.xy + vec2(1, 0) + i.z * 7.1).x, f.x), mix(hash22(i.xy + vec2(0, 1) + i.z * 7.1).x, hash22(i.xy + vec2(1, 1) + i.z * 7.1).x, f.x), f.y);
	float b = mix(mix(hash22(i.xy + i.z * 7.1 + 7.1).x, hash22(i.xy + vec2(1, 0) + i.z * 7.1 + 7.1).x, f.x), mix(hash22(i.xy + vec2(0, 1) + i.z * 7.1 + 7.1).x, hash22(i.xy + vec2(1, 1) + i.z * 7.1 + 7.1).x, f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	at = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	kind_rough = UV.x;
}

void fragment() {
	int kind = int(kind_rough);
	float rough = clamp((fract(kind_rough) - 0.05) / 0.9, 0.03, 1.0);
	bool painted = kind == 1, lamp = kind >= 3 && kind <= 6, wheel = kind == 8 || kind == 9;
	vec3 base = painted ? paint : COLOR.rgb;
	vec3 glow = vec3(0.0);
	if (UV2.x >= 0.0) base = texture(lamps, UV2).rgb;
	float bright = max(base.r, max(base.g, base.b));
	if (kind == 3) glow = vec3(1.0, 0.95, 0.86) * (0.25 + bright * bright) * lit.x * 9.0;
	if (kind == 4) glow = vec3(1.0, 0.02, 0.008) * (0.15 + bright) * lit.y * 3.2;
	if (kind == 5 || kind == 6) glow = vec3(1.0, 0.27, 0.008) * (0.2 + bright) * (kind == 5 ? lit.z : lit.w) * 3.0;
	if (lamp) {      // they shine outwards: nobody sees them from behind, through the windows
		float towards = dot(normalize(eye - at), normalize(vec3(sign(at.x) * 0.35, 0.0, sign(at.z))));
		glow *= smoothstep(-0.05, 0.2, towards) * (kind == 3 ? mix(0.3, 1.0, pow(max(towards, 0.0), 3.0)) : 1.0);
	}
	float spots = patch(at * 7.0) * 0.6 + patch(at * 29.0) * 0.4;
	float low = wheel ? 0.6 : clamp(0.9 - at.y * 0.9, 0.0, 1.0);
	float dusty = smoothstep(0.0, 0.5, dirt * (0.5 + low) - spots * 0.45) * clamp(dirt * 1.5, 0.0, 0.8);
	ALBEDO = mix(base, DUST_COLOR * (0.6 + 0.4 * spots), dusty);
	METALLIC = kind == 2 ? 1.0 - dusty : kind == 9 ? 0.7 * (1.0 - dusty) : kind == 3 && UV2.x < 0.0 ? 0.6 : painted ? 0.25 * (1.0 - dusty) : 0.0;
	ROUGHNESS = mix(rough, 0.95, dusty);
	SPECULAR = kind == 7 || kind == 8 ? 0.3 : 0.5;
	AO = mix(1.0, UV.y, 0.9);
	AO_LIGHT_AFFECT = 0.3;
	CLEARCOAT = (painted || kind == 10 ? 1.0 : lamp ? 0.8 : 0.0) * (1.0 - dusty);
	CLEARCOAT_ROUGHNESS = 0.04;
	EMISSION = glow;
	float close = weather_rain * (1.0 - smoothstep(2.5, 9.0, length(VERTEX)));
	if (close > 0.0 && !wheel) {
		vec4 w = beads(at, 0.012) + beads(at + 3.7, 0.021);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(w.xyz, 0.0)).xyz * 0.5 * close);
		ROUGHNESS = mix(ROUGHNESS, 0.08, clamp(w.w, 0.0, 1.0) * close);
	}
	if (weather_wet > 0.0) ROUGHNESS *= mix(1.0, 0.75, weather_wet);
}
