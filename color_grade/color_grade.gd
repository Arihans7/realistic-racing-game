class_name ColorGrade
extends RefCounted
## One colour table per map: contrast, warm lights, cool shadows, saturation.

const COAST := {"shadow": Color(0.955, 0.995, 1.06), "light": Color(1.045, 1.0, 0.93), "contrast": 1.10, "saturation": 1.10}
const SUNNY := {"shadow": Color(0.985, 1.0, 1.03), "light": Color(1.015, 1.0, 0.975), "contrast": 1.08, "saturation": 1.03}
const RAIN := {"shadow": Color(0.95, 1.0, 1.06), "light": Color(0.97, 1.0, 1.03), "contrast": 1.08, "saturation": 0.90}
const DUST := {"shadow": Color(1.04, 1.0, 0.95), "light": Color(1.04, 1.0, 0.94), "contrast": 1.05, "saturation": 0.95}
const SIZE := 33

static func map(c: Color, p: Dictionary) -> Color:
	var l := c.get_luminance()
	var tone := (p.shadow as Color).lerp(p.light, smoothstep(0.1, 0.65, l))
	var out := Color(c.r * tone.r, c.g * tone.g, c.b * tone.b)
	var g := out.get_luminance()
	for i in 3:
		var v: float = g + (out[i] - g) * p.saturation
		v = clampf(v, 0.0, 1.0)
		var s := v * v * (3.0 - 2.0 * v)
		out[i] = clampf(lerpf(v, s, (p.contrast - 1.0) * 3.0), 0.0, 1.0)
	return out

static func make(p: Dictionary) -> ImageTexture3D:
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGB8, SIZE, SIZE, SIZE, false, slices(p))
	return t

## The table's pictures. Slow enough (some 50 ms) to be worth a thread of its own while the weather changes.
static func slices(p: Dictionary) -> Array[Image]:
	var out: Array[Image] = []
	for b in SIZE:
		var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
		for g in SIZE:
			for r in SIZE: img.set_pixel(r, g, map(Color(r, g, b) / (SIZE - 1.0), p))
		out.append(img)
	return out
