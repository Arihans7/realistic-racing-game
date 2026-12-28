shader_type spatial;
// One-piece racing leathers with gloves and boots: panels, stitched seams, stretch ribs, perforated chest, folds, hard armour.
#include "res://pbr_material/rider.gdshaderinc"

varying float kind;      // 0 leather, 1 glove, 2 boot, 3 hard armour, 4 sole
void vertex() {
	rest = vec3(UV.x, 1.0 - UV.y, UV2.x);
	kind = 1.0 - UV2.y;
}
float bell(float x, float wide) { x /= wide; return exp(-x * x); }

float along(vec3 p, vec3 a, vec3 b, out float off) {
	vec3 d = b - a;
	float t = dot(p - a, d) / dot(d, d);
	off = length(p - a - d * t);
	return t;
}

void fragment() {
	vec3 p = vec3(abs(rest.x), rest.yz);
	vec3 shoulder = vec3(0.184, 1.412, -0.016), elbow = vec3(0.305, 1.145, -0.004), wrist = vec3(0.401, 0.924, 0.079);
	float r1, r2;
	float up_arm = along(p, shoulder, elbow, r1), low_arm = along(p, elbow, wrist, r2);
	float arm = step(0.95, p.y + 0.0) * step(0.20 - 0.35 * (1.40 - p.y) * step(p.y, 1.40), p.x) * step(0.155, p.x);
	arm = max(arm, step(0.30, p.x) * step(0.70, p.y));
	float legs = 1.0 - step(0.90, p.y);
	float trunk = (1.0 - arm) * (1.0 - legs);
	float out_arm = dot(normalize(p - mix(shoulder, wrist, clamp((up_arm) * 0.5, 0.0, 1.0)) + 1e-5), normalize(vec3(0.9, 0.35, 0.0)));

	vec3 black = vec3(0.014, 0.014, 0.016), white = vec3(0.74, 0.74, 0.73);
	vec3 c = black;
	float rough = 0.50, metal = 0.0, seam = 0.0, rib = 0.0;

	// trunk: coloured chest and shoulders, a white chevron, black flanks and back of the waist
	float chest = 1.225 - p.y + 0.30 * abs(p.x) * step(0.0, p.z) + 0.10 * abs(p.x);
	float flank = p.x - 0.118 - 0.10 * (p.y - 1.10);
	c = mix(c, color, trunk * inside(chest));
	c = mix(c, white, trunk * inside(abs(chest - 0.022) - 0.013));
	c = mix(c, color, trunk * inside(max(abs(p.x) - 0.040 - 0.05 * (p.y - 1.0), max(p.y - 1.17, 0.96 - p.y))) * step(p.z, 0.0));
	c = mix(c, black, trunk * inside(p.x * 0.6 + 1.455 - p.y * 1.0 - 0.0) * step(1.47, p.y));
	seam = max(seam, trunk * max(line(flank, 0.003), line(chest, 0.003)));
	rib = max(rib, trunk * inside(max(abs(p.y - 1.045) - 0.050, -(p.z + 0.035))) );      // stretch panel over the kidneys
	c = mix(c, black, rib);

	// arms: coloured outside, white ring, black below the elbow with a coloured flash
	float t = up_arm < 1.0 ? up_arm : 1.0 + low_arm;
	c = mix(c, color, arm * inside(t - 0.66));
	c = mix(c, white, arm * inside(abs(t - 0.70) - 0.045));
	c = mix(c, color, arm * inside(max(abs(t - 1.52) - 0.24, 0.012 - (p.x - mix(elbow.x, wrist.x, clamp(low_arm, 0.0, 1.0))))));
	seam = max(seam, arm * max(line((t - 0.655) * 0.29, 0.003), line((t - 1.27) * 0.25, 0.003)));
	rib = max(rib, arm * inside(max(abs(t - 0.98) - 0.13, p.x - mix(shoulder.x, elbow.x, clamp(up_arm, 0.0, 1.0)) - 0.006 + 0.02)));

	// legs
	float kx = mix(0.181, 0.1344, clamp((p.y - 0.089) / 0.425, 0.0, 1.0));
	kx = p.y > 0.5145 ? mix(0.1344, 0.0945, (p.y - 0.5145) / 0.43) : kx;
	float outer = p.x - kx;
	c = mix(c, color, legs * inside(max(max(0.60 - p.y, p.y - 0.86), 0.020 + 0.30 * (p.y - 0.73) - outer)));
	c = mix(c, white, legs * inside(max(max(0.60 - p.y, p.y - 0.86), abs(outer - 0.012 - 0.30 * (p.y - 0.73)) - 0.006)));
	seam = max(seam, legs * step(0.36, p.y) * line(outer - 0.004 - 0.30 * (p.y - 0.73), 0.003));
	rib = max(rib, legs * inside(max(abs(p.y - 0.600) - 0.030, -(p.z - 0.005))));
	rib = max(rib, legs * inside(max(abs(p.y - 0.500) - 0.055, p.z + 0.030)));
	c = mix(c, black, rib);

	// folds: across the limbs and the waist, deep where the body bends, hardly any on tight panels
	float leather = 1.0 - step(0.5, kind);
	float bends = 0.10 + 0.95 * arm * (bell(p.y - 1.145, 0.075) + 0.7 * bell(p.y - 1.33, 0.06)) + trunk * (0.75 * bell(p.y - 1.00, 0.07) + 0.6 * bell(p.x - 0.155, 0.03) * bell(p.y - 1.27, 0.10))
		+ legs * (0.95 * bell(p.y - 0.55, 0.075) + 0.8 * bell(p.y - 0.87, 0.06) + 0.3);
	bends *= mix(1.0, 0.45, arm * step(0.0, out_arm)) * (1.0 - rib);
	vec3 warp = vec3(noise3(rest * 13.0), noise3(rest * 13.0 + 5.1), noise3(rest * 13.0 + 9.7)) - 0.5;
	float across = 1.0 - abs(2.0 * noise3(rest * vec3(17.0, 58.0, 17.0) + warp * 2.6) - 1.0);
	float small = 1.0 - abs(2.0 * noise3(rest * vec3(44.0, 95.0, 44.0) + warp * 4.0) - 1.0);
	float fold = (across * across * 0.72 + small * small * 0.28) * clamp(bends, 0.0, 1.2);
	float height = leather * (fold * 0.0042 + noise3(rest * 24.0) * 0.0012);
	c *= mix(1.0, 0.60 + 0.52 * clamp(fold / max(bends, 0.1), 0.0, 1.0), leather * clamp(bends, 0.0, 1.0) * 0.75);

	// gloves, boots, soles, armour
	float glove = step(0.5, kind) * step(kind, 1.5), boot = step(1.5, kind) * step(kind, 2.5), hard = step(2.5, kind) * step(kind, 3.5), sole = step(3.5, kind);
	vec3 gear = black * 1.25;
	float wr = p.y - 0.924;      // above the wrist
	gear = mix(gear, color, glove * inside(abs(wr - 0.070) - 0.020));
	gear = mix(gear, white, glove * inside(abs(wr - 0.046) - 0.0035));
	float outer_boot = p.x - 0.19;
	gear = mix(gear, color, boot * inside(max(abs(p.y - 0.215) - 0.070, 0.000 - (p.x - mix(0.1806, 0.150, clamp((p.y - 0.089) * 3.0, 0.0, 1.0))) + 0.012)));
	gear = mix(gear, white, boot * inside(max(abs(p.y - 0.058 - 0.16 * (0.12 - p.z)) - 0.005, 0.03 - p.z)));
	gear = mix(gear, color, boot * inside(0.300 - p.y));
	float cut = glove * max(line(wr - 0.030, 0.003), line(wr - 0.092, 0.003)) + boot * max(line(p.y - 0.135 + 0.2 * (p.z - 0.05), 0.0035), max(line(p.y - 0.300, 0.0035), line(p.z - 0.150 + 0.3 * (p.y - 0.03), 0.0035)));
	float gear_rib = boot * inside(max(abs(p.y - 0.165) - 0.022, p.z - 0.055)) + glove * inside(abs(wr - 0.010) - 0.014);
	c = mix(c, gear, step(0.5, kind));
	rough = mix(rough, 0.42, glove + boot);
	seam = mix(seam, clamp(cut, 0.0, 1.0), glove + boot);
	rib = mix(rib, clamp(gear_rib, 0.0, 1.0), glove + boot);
	height += (glove + boot) * (noise3(rest * 60.0) * 0.0007 + small * small * 0.0011);
	c = mix(c, vec3(0.013), sole);
	rough = mix(rough, 0.92, sole);
	height -= sole * 0.0012 * step(0.45, fract(p.z * 55.0)) * step(p.y, 0.004);
	// armour: dark satin plastic, titanium on shoulders and knuckles, scraped sliders on knees and elbows
	float slider = max(step(length(p - vec3(0.196, 0.49, 0.03)), 0.11), step(length(p - vec3(0.35, 1.13, 0.01)), 0.08));
	float steel = hard * max(step(1.36, p.y), step(0.36, p.x) * step(p.y, 0.90)) * (1.0 - slider);
	float scrape = noise3(vec3(p.x * 40.0, p.y * 420.0, p.z * 60.0)) * 0.6 + noise3(vec3(p.x * 90.0, p.y * 1100.0, p.z * 140.0)) * 0.4;
	c = mix(c, vec3(0.022, 0.022, 0.025), hard);
	c = mix(c, vec3(0.20, 0.205, 0.215), steel);
	c = mix(c, mix(vec3(0.030), vec3(0.13), scrape * scrape), hard * slider);
	rough = mix(rough, mix(0.30, 0.26, steel), hard);
	rough = mix(rough, 0.75, hard * slider);
	metal = steel * 0.95;
	height += hard * slider * scrape * 0.0007;
	seam *= 1.0 - max(hard, sole);
	rib *= 1.0 - max(hard, sole);

	// close to: grain and holes; seams are grooves with a row of stitches on either side
	float px = length(fwidth(rest));
	float near = 1.0 - smoothstep(0.0005, 0.0018, px), mid = 1.0 - smoothstep(0.0012, 0.0040, px);
	float soft = 1.0 - max(hard, sole);
	float grain = noise3(rest * 620.0) * 0.6 + noise3(rest * 1300.0) * 0.4;
	height += soft * near * grain * 0.00022;
	rough += soft * (noise3(rest * 35.0) - 0.5) * 0.14 + soft * near * (0.5 - grain) * 0.10;
	float wave = 0.5 + 0.5 * cos(p.y * 560.0);
	height += rib * mid * wave * 0.0022;
	c = mix(c, black, rib * leather);
	c *= mix(1.0, 0.45 + 0.55 * wave, rib * mid);
	height -= seam * 0.0016 * mid;
	c = mix(c, black * 0.5, seam * 0.8);
	vec2 cell = fract(vec2(p.x, p.y) * 150.0) - 0.5;
	float holes = leather * trunk * near * step(0.03, p.z) * step(p.y, 1.36) * step(1.06, p.y) * (1.0 - smoothstep(0.15, 0.23, length(cell)));
	holes = max(holes, leather * legs * near * step(0.0, p.z) * step(abs(p.y - 0.74), 0.07) * step(outer, 0.0) * (1.0 - smoothstep(0.15, 0.23, length(cell))));
	c *= 1.0 - 0.8 * holes;
	height -= holes * 0.0006;
	rough = clamp(mix(rough, 0.85, max(seam, holes) * 0.7), 0.05, 1.0);

	float dusty = dust_on(rest);
	ALBEDO = mix(c, dirt_color * 0.8, dusty);
	ROUGHNESS = mix(rough, 0.95, dusty);
	METALLIC = metal * (1.0 - dusty);
	SPECULAR = mix(0.38, 0.5, max(hard, boot));
	NORMAL = raised(NORMAL, VERTEX, height);
	float close = weather_rain * (1.0 - smoothstep(2.5, 12.0, length(VERTEX)));
	ROUGHNESS = mix(ROUGHNESS, 0.14, clamp(weather_rain, 0.0, 1.0) * 0.75);
	ALBEDO *= mix(1.0, 0.72, clamp(weather_rain, 0.0, 1.0));
	if (close > 0.0) {
		vec4 w = beads(rest, 0.011);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(w.xyz, 0.0)).xyz * 0.4 * close);
	}
}
