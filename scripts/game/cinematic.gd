class_name CinematicShots
extends RefCounted
## Films the car like a TV crew: picks a shot, holds it for some seconds, cuts to another kind.
## A shot whose view gets blocked by a hill, a rock or a wall is cut short.

enum Kind { ROADSIDE, TRACKING, FLANK, FRONT, CRANE, ORBIT }
const SLOW := 4.0            # m/s; below this only shots that move by themselves
var kind := Kind.ORBIT
var count := 0               # shots so far
var eye := Vector3.ZERO
var look := Vector3.FORWARD
var fov := 40.0
var _age := 0.0
var _length := 0.0
var _side := 1.0
var _roll := 0.0             # one random number that makes shots of a kind differ
var _blocked := 0.0
var _heading := Vector3.FORWARD

func restart() -> void:
	_length = 0.0

## Moves the shot along. Returns true when it cut to a new one.
func step(dt: float, car: Car, xf: Transform3D, track: Track) -> bool:
	_age += dt
	var flat := (-xf.basis.z * Vector3(1, 0, 1)).normalized()
	_heading = _heading.slerp(flat, 1.0 - exp(-4.0 * dt)).normalized() if _heading.dot(flat) > -0.9 else flat
	var cut := _age >= _length
	if not cut:
		_frame(car, xf, dt)
		_blocked = _blocked + dt if _hidden(car, xf) else 0.0
		var gone := kind == Kind.ROADSIDE and _age > 1.0 and eye.distance_to(xf.origin) > 40.0 and (xf.origin - eye).dot(car.linear_velocity) > 0.0
		cut = _blocked > 0.2 or gone or (kind == Kind.ROADSIDE and absf(car.speed_mps) < SLOW and _age > 3.0)
	if cut:
		_heading = flat
		_choose(car, xf, track)
	return cut

func _choose(car: Car, xf: Transform3D, track: Track) -> void:
	var kinds: Array = Kind.values()
	if absf(car.speed_mps) < SLOW: kinds.erase(Kind.ROADSIDE)
	else: kinds.append(Kind.ROADSIDE)              # the best one at speed: twice as likely
	if count > 0: while kinds.has(kind): kinds.erase(kind)
	kinds.shuffle()
	count += 1
	for k in kinds + [Kind.ORBIT, Kind.CRANE]:
		kind = k
		_age = 0.0
		_blocked = 0.0
		_side = [-1.0, 1.0].pick_random()
		_roll = randf()
		_length = lerpf(4.0, 6.5, randf())
		if kind == Kind.ROADSIDE:
			if not _stand(car, xf, track): continue
			_length = 9.0
		_frame(car, xf, 10.0)
		if not _hidden(car, xf): return

## Puts the camera on a tripod beside the road, where the car is about to pass.
func _stand(car: Car, xf: Transform3D, track: Track) -> bool:
	var here := track.curve.get_closest_offset(xf.origin)
	var road := track.road_transform(here)
	if road.origin.distance_to(xf.origin) > track.half_width + 6.0: return false       # off the road nobody knows where it will go
	var way := signf(car.linear_velocity.dot(-road.basis.z))
	var spot := track.road_transform(here + way * clampf(car.linear_velocity.length() * lerpf(1.6, 2.4, _roll), 18.0, 90.0))
	var at := spot * Vector3(_side * (track.half_width + lerpf(0.8, 3.0, randf())), 0, 0)
	var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 6.0, 1)
	var hit := car.get_world_3d().direct_space_state.intersect_ray(down)
	if hit.is_empty(): return false
	eye = hit.position + Vector3.UP * lerpf(0.5, 1.9, randf())
	return true

func _frame(car: Car, xf: Transform3D, dt: float) -> void:
	var size := car.spec.size
	var t := clampf(_age / maxf(_length, 0.1), 0.0, 1.0)
	var base := Transform3D(Basis.looking_at(_heading, Vector3.UP), xf.origin + Vector3.DOWN * car.spec.cg_height)     # on the road below the car
	var want := 40.0
	look = base * Vector3(0, size.y * 0.45, 0)
	match kind:
		Kind.ROADSIDE:
			want = clampf(rad_to_deg(2.0 * atan(size.z * lerpf(0.62, 0.9, _roll) / maxf(eye.distance_to(look), 1.0))), 7.0, 58.0)
		Kind.TRACKING:
			eye = base * Vector3(_side * (size.x * 0.5 + lerpf(3.2, 4.2, _roll)), lerpf(0.45, 1.1, _roll), lerpf(-2.4, 2.0, t))
			want = 46.0
		Kind.FLANK:
			eye = base * Vector3(_side * (size.x * 0.5 + 0.55), lerpf(0.45, 0.75, _roll), size.z * 0.5 + lerpf(1.2, 0.5, t))
			look = base * Vector3(_side * 0.55, 0.55, -size.z * 0.35)
			want = 56.0
		Kind.FRONT:
			eye = base * Vector3(_side * lerpf(0.6, 2.6, t), lerpf(0.4, 0.9, _roll), -size.z * 0.5 - lerpf(5.5, 3.6, t))
			want = 40.0
		Kind.CRANE:
			eye = base * Vector3(_side * lerpf(5.0, 1.0, t), lerpf(7.0, 2.2, t), size.z * 0.5 + lerpf(8.0, 5.0, t))
			want = 42.0
		Kind.ORBIT:
			var a := _roll * TAU + _side * t * 1.5
			eye = base * Vector3(sin(a) * 6.2, lerpf(0.8, 1.7, _roll), cos(a) * 6.2)
			want = 42.0
	fov = lerpf(fov, want, 1.0 - exp(-8.0 * dt))
	if kind != Kind.ROADSIDE: _keep_above_ground(car, xf)

func _keep_above_ground(car: Car, xf: Transform3D) -> void:
	var from := Vector3(eye.x, maxf(eye.y, xf.origin.y) + 1.0, eye.z)
	var hit := car.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 12.0, 1))
	if hit: eye.y = maxf(eye.y, hit.position.y + 0.3)

func _hidden(car: Car, xf: Transform3D) -> bool:
	return not car.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, xf.origin + Vector3.UP * 0.5, 1)).is_empty()
