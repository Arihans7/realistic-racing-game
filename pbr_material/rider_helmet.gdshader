shader_type spatial;
// Full-face racing helmet: lacquered shell with a design in the rider's colour, dark mirrored visor, vents.
#include "res://pbr_material/rider.gdshaderinc"

void vertex() { rest = vec3(UV.x, 1.0 - UV.y, UV2.x); }

void fragment() {
	vec3 h = rest;      // from the middle of the helmet
	float ax = abs(h.x);
	float round_it = atan(ax, h.z + 0.02);
	vec3 white = vec3(0.78, 0.78, 0.77), black = vec3(0.012, 0.012, 0.014);
	vec3 c = white;
	float rough = 0.16, coat = 1.0, metal = 0.0;
	// design: colour over the crown and swept back along the sides, black chin
	float sweep_line = h.y - 0.030 - 0.42 * (-h.z) - 0.10 * ax;
	c = mix(c, color, inside(-(h.y - 0.092 + 0.25 * max(-h.z, 0.0))));
	c = mix(c, color, inside(abs(h.y + 0.030 + 0.40 * h.z + 0.02) - 0.026) * step(0.045, ax));
	c = mix(c, black, inside(abs(h.y + 0.030 + 0.40 * h.z + 0.02) - 0.034) * step(0.045, ax) * (1.0 - inside(abs(h.y + 0.030 + 0.40 * h.z + 0.02) - 0.026)));
	c = mix(c, color, inside(ax - 0.020) * step(h.z, 0.10) * step(0.0, h.y));
	c = mix(c, black, inside(h.y + 0.078 + 0.10 * max(h.z, 0.0)) );
	c = mix(c, black, inside(abs(ax - 0.020) - 0.002) * step(0.05, h.y));
	// visor
	float lo = -0.038 + 0.016 * round_it * round_it, hi = 0.056 - 0.010 * round_it * round_it;
	float visor = max(max(lo - h.y, h.y - hi), (round_it - 1.32) * 0.12);
	visor = max(visor, -(h.z + 0.02));
	float in_visor = inside(visor);
	float gap = line(visor - 0.001, 0.0045);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 iridium = mix(vec3(0.16, 0.05, 0.30), vec3(0.05, 0.16, 0.34), smoothstep(0.2, 0.9, facing)) * 0.55;
	c = mix(c, iridium, in_visor);
	rough = mix(rough, 0.045, in_visor);
	metal = in_visor * 0.92;
	// hinge plates, vents in the chin and on the brow
	float hinge = length(vec2(h.y - 0.012, h.z - 0.004)) - 0.020;
	float plate = inside(hinge) * step(0.09, ax);
	c = mix(c, black * 2.0, plate);
	float vent = max(abs(h.y + 0.070 - 0.10 * ax) - 0.0065, abs(ax - 0.020) - 0.014);
	float brow = max(abs(h.y - 0.090) - 0.004, abs(ax - 0.034) - 0.014);
	float holes = max(inside(vent), inside(brow)) * step(0.03, h.z);
	c = mix(c, vec3(0.004), holes);
	c = mix(c, black * 0.5, gap);
	rough = mix(rough, 0.7, max(max(holes, gap), 0.0));
	coat *= 1.0 - max(holes, max(gap, in_visor));
	float under = inside(h.y + 0.104);
	c = mix(c, vec3(0.010), under);
	rough = mix(rough, 0.95, under);
	coat *= 1.0 - under;

	float dusty = dust_on(rest + vec3(0.0, 0.9, 0.0)) * (1.0 - 0.6 * in_visor);
	ALBEDO = mix(c, dirt_color * 0.8, dusty);
	ROUGHNESS = mix(rough, 0.9, dusty);
	METALLIC = metal * (1.0 - dusty);
	SPECULAR = 0.5;
	CLEARCOAT = coat * (1.0 - dusty);
	CLEARCOAT_ROUGHNESS = 0.03;
	float close = weather_rain * (1.0 - smoothstep(2.5, 9.0, length(VERTEX)));
	if (close > 0.0) {
		vec4 w = beads(rest, 0.009) + beads(rest + 3.7, 0.015);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(w.xyz, 0.0)).xyz * 0.55 * close);
	}
}
