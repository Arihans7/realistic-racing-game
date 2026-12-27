shader_type spatial;
// Woven carbon under clear lacquer, laid by the shape of the panel: needs no picture and no UVs.
uniform float dirt : hint_range(0.0, 1.0) = 0.0;
uniform vec3 dirt_color : source_color = vec3(0.45, 0.36, 0.25);
varying vec3 at;
varying vec3 way;
void vertex() {
	at = VERTEX;
	way = NORMAL;
}
void fragment() {
	vec3 n = abs(way);
	vec2 p = (n.y > n.x && n.y > n.z ? at.xz : n.x > n.z ? at.zy : at.xy) * 260.0;   // threads of 3.8 mm
	vec2 cell = floor(p);
	float over = step(mod(cell.x + cell.y, 4.0), 1.5);          // twill: two over, two under
	vec2 f = fract(p) - 0.5;
	float bow = over > 0.5 ? f.x : f.y;
	float near = 1.0 - smoothstep(0.25, 0.9, max(length(dFdx(p)), length(dFdy(p))));
	vec3 side = normalize(dFdx(VERTEX));
	vec3 up = normalize(cross(NORMAL, side));
	float shine = mix(0.5, over, near);
	float low = clamp(0.95 - at.y * 1.05, 0.0, 1.0);
	float dusty = clamp((dirt - 0.03) * (0.4 + low) * 0.9, 0.0, 0.8);
	ALBEDO = mix(mix(vec3(0.018), vec3(0.052, 0.054, 0.058), shine), dirt_color * 0.8, dusty) * mix(1.0, COLOR.r, 0.6);
	METALLIC = 0.35 * (1.0 - dusty);
	ROUGHNESS = mix(0.42, 0.95, dusty);
	NORMAL = normalize(NORMAL + (over > 0.5 ? side : up) * bow * 0.30 * near * (1.0 - dusty));
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.25;
	CLEARCOAT = 1.0 - dusty;
	CLEARCOAT_ROUGHNESS = 0.03;
}
