shader_type spatial;
// Lamp units: the sheet shows the little LEDs, this lights them up.
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform float energy = 1.0;
void fragment() {
	vec3 c = texture(color_map, UV).rgb;
	float l = max(c.r, max(c.g, c.b));
	ALBEDO = tint * l * 0.3;
	ROUGHNESS = 0.15;
	EMISSION = tint * l * l * energy;
}
