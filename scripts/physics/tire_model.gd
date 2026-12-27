class_name TireModel
extends RefCounted
## Combined-slip tyre curve (Pacejka shape, normalised so that slip 1.0 is peak grip).

static func peak_mu(load: float, spec: CarSpec, surf: Dictionary) -> float:
	var sens := clampf(1.0 - spec.load_sensitivity * (load / spec.nominal_load - 1.0), 0.6, 1.15)
	return spec.tire_mu * surf.mu * (spec.loose_grip if surf.loose else 1.0) * sens

const AIR := 25.0       # degrees

## Grip at this tread temperature: 1 on cold rubber, most at 85 to 115 degrees, less once it is overheated and greasy.
static func warmth(temp: float) -> float:
	return 1.0 + 0.07 * clampf((temp - 40.0) / 45.0, 0.0, 1.0) - 0.17 * clampf((temp - 115.0) / 85.0, 0.0, 1.0)

## Tread temperature after dt: sliding heats it, the air and the road cool it.
static func heated(temp: float, force_n: float, slide: float, speed: float, dt: float, cool := 1.0) -> float:
	var over := temp - AIR
	return temp + dt * (force_n * minf(slide, 18.0) * 0.00061 - over * (1.0 + over / 250.0) * (1.0 + speed / 40.0) * cool / 10.0)

## x: force along the wheel, y: sideways. Both have the sign of the slip that causes them.
static func force(kappa: float, tan_alpha: float, load: float, spec: CarSpec, surf: Dictionary) -> Vector2:
	if load <= 0.0:
		return Vector2.ZERO
	var x: float = kappa / surf.peak_k
	var y: float = tan_alpha / surf.peak_a
	var s := sqrt(x * x + y * y)
	if s < 1e-6:
		return Vector2.ZERO
	var c: float = surf.shape
	var grip := sin(c * atan(tan(PI / (2.0 * c)) * s)) * peak_mu(load, spec, surf) * load
	return Vector2(x, y) * (grip / s)
