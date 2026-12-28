class_name Traffic
extends Node3D
## Ordinary cars on the player's part of the lap, both ways. A quarter of them think in each tick, all of them move in every tick.
## Who falls far behind comes back further on, where nobody is looking.

const COUNT := 14
const MIX: Array[StringName] = [&"civic", &"prado", &"crown", &"fuso", &"victoria", &"van", &"civic", &"bus", &"prado", &"crown", &"civic", &"victoria", &"fuso", &"prado"]
const SLICES := 4             # ticks between two decisions of one driver
const STEP := 10.0            # metres between two entries of the road's tables
const AHEAD := Vector2(360.0, 1500.0)      # metres in front of the player where cars appear
const BEHIND := Vector2(220.0, 400.0)     # not beyond FORGET
const FORGET := Vector2(1800.0, 420.0)     # ahead and behind: further away they may go
const ROOM := 60.0            # nobody this near when the player lands somewhere
const NOTICE := 400.0
const LET_BY := 60.0          # who lets somebody round a wreck stops this far away
const DOT := 1000.0           # from here on a car is hardly a pixel high

## Something on the road, as numbers.
class Thing:
	var s := 0.0
	var x := 0.0              # metres right of the centre line
	var half_wide := 1.0
	var half_long := 2.2
	var v := 0.0              # along the lap
	var car: TrafficCar       # null: the player
	var there := false
	var still := false

var track: Track
var cars: Array[TrafficCar] = []
var player: Car:
	set(c):
		player = c
		make_room()
var _things: Array[Thing] = []      # the player's comes last
var _me := Thing.new()
var _lap := 1.0
var _limit := {1: PackedFloat32Array(), -1: PackedFloat32Array()}      # m/s
var _radius := PackedFloat32Array()
var _open := {1: PackedByteArray(), -1: PackedByteArray()}             # where overtaking is allowed
var _tick := 0
var _on := true
var _missing := COUNT
var _grip := 1.0
var voices: Array[TrafficVoice] = []
var _near: Array[TrafficCar] = []          # those within earshot, nearest first
var _beams: Array[SpotLight3D] = []        # only two cars really light up the road
var _spray: Array[GPUParticles3D] = []
var _ear := Vector3.ZERO

func _init(on: Track = null) -> void:
	track = on
	name = "Traffic"

func _ready() -> void:
	_survey()
	for i in 5:
		voices.append(TrafficVoice.new())
		add_child(voices[i])
	for i in 2:
		_beams.append(_make_beam())
		add_child(_beams[i])
	for i in 4:
		_spray.append(CarEffects.spray_emitter())
		_spray[i].amount = 90
		_spray[i].position.y = -1000.0
		add_child(_spray[i])
	Components.register(&"traffic", _switch)

func _switch(on: bool) -> void:
	_on = on
	if on and cars.is_empty(): _fill()
	elif not on:
		_near.clear()
		for v in voices: v.follow(null)
		for l in _beams: l.visible = false
		for p in _spray: p.emitting = false
		for c in cars: c.free()
		cars.clear()
		_things.clear()

func _fill() -> void:
	for i in COUNT:
		var c := TrafficCar.new(MIX[i])
		add_child(c)
		cars.append(c)
		var t := Thing.new()
		t.car = c
		t.half_wide = c.size.x * 0.5
		t.half_long = c.size.z * 0.5
		_things.append(t)
	_things.append(_me)

## Reads the road once: how fast each bend may be taken, braking for it in time, and where one can see far enough to overtake.
func _survey() -> void:
	_lap = track.length()
	var n := int(_lap / STEP)
	for i in n: _radius.append(1.0 / maxf(absf(track.bend(i * _lap / n)), 0.001))
	var hole := track.tunnel()
	for way: int in [1, -1]:
		var fast := PackedFloat32Array()
		var free := PackedByteArray()
		for i in n:
			fast.append(sqrt(TrafficDriver.BEND * _radius[i]))
			var good := true
			for k in 26:
				var j := posmod(i + k * way, n)
				var d := j * _lap / n
				if d > hole.x - 20.0 and d < hole.y + 20.0 or (k < 22 and _radius[j] < TrafficDriver.TIGHT): good = false
			free.append(1 if good else 0)
		for lap in 2:         # twice round, so that the seam is right too
			for k in n:
				var i := posmod(-k * way, n)
				var next := posmod(i + way, n)
				fast[i] = minf(fast[i], sqrt(fast[next] * fast[next] + 2.0 * 1.3 * STEP))
		_limit[way] = fast
		_open[way] = free

func _physics_process(dt: float) -> void:
	advance(dt)

func advance(dt: float) -> void:
	if not _on or player == null or not player.is_inside_tree(): return
	var slice := _tick % SLICES
	_tick += 1
	if slice == 0:
		_find_player()
		_grip = Surfaces.weather_grip()
	_let_go(dt)
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else player.global_position
	for i in cars.size():
		var c := cars[i]
		if not c.on_road: continue
		var turn := i % SLICES
		if c.loose:
			if turn == slice: _watch(c, i, eye)
			continue
		if turn == slice: _think(c, i, dt * SLICES, eye)
		var far := c.global_position.distance_squared_to(eye)
		var since := posmod(slice - turn, SLICES) + 1
		if far < 90000.0 or since == SLICES: c.move(since / float(SLICES), dt, far < 6400.0)
	if slice == 1 or _missing > 4: _bring_one()
	if _tick % 8 == 1: _listen(eye)
	_attend(dt, eye)

## Whoever is about to be touched by the player or by a car that slides about becomes a real body, a tick before it happens.
func _let_go(dt: float) -> void:
	var half := Vector2(player.spec.size.x, player.spec.size.z) * 0.5
	var ahead := player.global_transform.translated_local(Vector3(0, 0, -player.spec.body_ahead))
	_touch(ahead.origin, -ahead.basis.z, half, player.linear_velocity, null, dt)
	for c in cars:
		if c.loose and c.on_road and not c.freeze: _touch(c.global_position, -c.global_basis.z, Vector2(c.size.x, c.size.z) * 0.5, c.linear_velocity, c, dt)

func _touch(at: Vector3, way: Vector3, half: Vector2, v: Vector3, who: TrafficCar, dt: float) -> void:
	for c in cars:
		if c == who or not c.on_road or not c.freeze: continue
		var there := c.global_position - at
		if there.length_squared() > 400.0 or there.y > 2.0 or there.y < -c.size.y - 1.0: continue
		var forward := -c.global_basis.z
		var its := forward * c.driver.v
		if meets(there, way, half, forward, Vector2(c.size.x, c.size.z) * 0.5, its - v, dt * 1.6): c.release()

## Whether two boxes, seen from above, touch within so many seconds. there: from the first to the second, v: how the second moves
## as the first sees it. They touch when they overlap on all four axes at the same moment.
static func meets(there: Vector3, way_a: Vector3, half_a: Vector2, way_b: Vector3, half_b: Vector2, v: Vector3, secs: float) -> bool:
	var d := Vector2(there.x, there.z)
	var a := Vector2(way_a.x, way_a.z).normalized()
	var b := Vector2(way_b.x, way_b.z).normalized()
	var moves := Vector2(v.x, v.z)
	var from := 0.0
	var to := secs
	for axis: Vector2 in [a, a.orthogonal(), b, b.orthogonal()]:
		var reach := absf(a.dot(axis)) * half_a.y + absf(a.orthogonal().dot(axis)) * half_a.x + absf(b.dot(axis)) * half_b.y + absf(b.orthogonal().dot(axis)) * half_b.x + 0.04
		var at := d.dot(axis)
		var speed := moves.dot(axis)
		if absf(speed) < 0.001:
			if absf(at) > reach: return false
			continue
		var one := (-reach - at) / speed
		var two := (reach - at) / speed
		from = maxf(from, minf(one, two))
		to = minf(to, maxf(one, two))
	return from <= to

## A wreck: the others steer round it, and once nobody looks it is cleared away.
func _watch(c: TrafficCar, index: int, eye: Vector3) -> void:
	var t := _things[index]
	_locate(t, c.global_transform, Vector2(c.size.x, c.size.z) * 0.5, c.linear_velocity)
	c.seen_from(c.global_position.distance_to(eye))
	c.horn = 0.0
	c.lamps(SLICES / float(Engine.physics_ticks_per_second), _dark(t.s))
	var far := c.global_position.distance_to(player.global_position)
	if c.global_position.y < -3.0 or (far > 150.0 or (far > 60.0 and _ahead(t.s) < 0.0)) and hidden(c.global_position): c.set_road(false)

func _find_player() -> void:
	_locate(_me, player.global_transform, Vector2(player.spec.size.x, player.spec.size.z) * 0.5, player.linear_velocity)

func _locate(t: Thing, body: Transform3D, half: Vector2, v: Vector3) -> void:
	t.s = track.curve.get_closest_offset(body.origin)
	var road := track.road_transform(t.s)
	var local := road.affine_inverse() * body.origin
	var turned := road.basis.inverse() * body.basis
	t.x = local.x
	t.v = -road.basis.z.dot(v)
	t.half_long = absf(turned.z.z) * half.y + absf(turned.x.z) * half.x
	t.half_wide = absf(turned.z.x) * half.y + absf(turned.x.x) * half.x
	t.there = absf(local.x) - t.half_wide < track.half_width - 0.3 and absf(local.y) < 4.0
	t.still = v.length() < 1.0

func _think(c: TrafficCar, index: int, dt: float, eye: Vector3) -> void:
	var d := c.driver
	var way := d.way
	var ahead := []
	var coming := []
	var lane := TrafficDriver.LANE * way
	var wide := c.size.x * 0.5 + 0.2
	var half := c.size.z * 0.5
	var chased := false
	var asked := false
	var trouble := false      # something stands about further on
	var blocked := false      # by the player
	for i in _things.size():
		var o := _things[i]
		if i == index or not o.there or (o.car and not o.car.on_road): continue
		var g := (o.s - d.s) * way
		if g > _lap * 0.5: g -= _lap
		elif g < -_lap * 0.5: g += _lap
		if g > NOTICE or g < -160.0: continue
		var v := o.v * way
		var gap := g - half - o.half_long
		if g < -o.half_long - half and (o.car == null or o.car.driver.passing):
			# somebody much faster behind, or already overtaking: stay in the lane
			if v > d.v + 4.0 and -g < (v - d.v) * 7.0 + 15.0: chased = true
		var other := {"gap": gap, "v": v, "length": o.half_long * 2.0, "still": o.still, "left": o.x * way - o.half_wide, "right": o.x * way + o.half_wide}
		if o.still and gap > 0.0: trouble = true
		if o.car and not o.car.loose and o.car.driver.way != way and o.car.driver.passing: other.stand = TrafficDriver.BERTH      # it must steer back past us
		if absf(o.x - lane) < o.half_wide + wide:
			var turning_back := v < -1.0 and o.car != null and not o.car.loose and o.car.driver.passing and gap > (d.v - v) * 4.0      # it will be gone by then
			if not turning_back: ahead.append(other)
			if o.car == null and gap > -1.0 and gap < TrafficDriver.FAR_BERTH + 3.0 and d.v < 0.5: blocked = true
		if o.car and not o.car.loose and o.car.driver.pleading and o.car.driver.way != way and gap > LET_BY and d.yielded < 14.0 and gap - LET_BY > d.v * d.v / 7.0:
			asked = true      # somebody waits at a wreck: stop short and let them through
			ahead.append({"gap": gap - LET_BY, "v": 0.0, "length": 1.0})
		if absf(o.x + lane) < o.half_wide + wide or (o.still and absf(o.x) < TrafficDriver.LANE and absf(o.x - lane) >= o.half_wide + wide):
			var against := other.duplicate()      # in the other lane, or in the middle between the two
			against.v = -v
			coming.append(against)
	var k := int(d.s / STEP) % _radius.size()
	d.limit = _limit[way][k]
	d.radius = _radius[k]
	d.may_pass = _open[way][k] == 1 and not trouble
	d.chased = chased
	d.yielded = d.yielded + dt if asked and d.v < 2.0 else maxf(d.yielded - dt * 0.3, 0.0)
	d.step(dt, ahead, coming, _lap, _grip)
	c.wait(dt, blocked)
	c.lamps(dt, _dark(d.s))
	var t := _things[index]
	t.s = d.s
	t.x = d.side
	t.v = d.v * way
	c.plan(track, dt, track.bend(d.s))
	c.seen_from(c.global_position.distance_to(eye))
	_forget(c)

func _dark(s: float) -> bool:
	var hole := track.tunnel()
	return Weather.falling > 0.3 or Weather.blowing > 0.3 or (s > hole.x - 30.0 and s < hole.y + 10.0)

func _make_beam() -> SpotLight3D:
	var l := SpotLight3D.new()
	l.light_color = Color(1.0, 0.93, 0.82)
	l.light_energy = 3.5
	l.spot_range = 38.0
	l.spot_angle = 30.0
	l.spot_angle_attenuation = 1.6
	l.distance_fade_enabled = true
	l.distance_fade_begin = 90.0
	l.distance_fade_length = 40.0
	l.visible = false
	return l

## Gives the voices, the two real lamps and the spray to the nearest cars.
func _listen(eye: Vector3) -> void:
	_near.clear()
	var far := {}
	for c in cars:
		if c.on_road:
			far[c] = c.global_position.distance_squared_to(eye)
			_near.append(c)
	_near.sort_custom(func(a, b): return far[a] < far[b])
	var heard := _near.slice(0, voices.size())
	for v in voices:
		if v.car in heard: heard.erase(v.car)
		else: v.follow(null)
	for v in voices:
		if v.car == null and not heard.is_empty(): v.follow(heard.pop_front())
	for i in _beams.size():
		var on: bool = i < _near.size() and _near[i].lit.x > 0.0 and far[_near[i]] < 16900.0
		if on and not _beams[i].visible: _beams[i].reset_physics_interpolation.call_deferred()
		_beams[i].visible = on
		_beams[i].light_volumetric_fog_energy = Weather.beams
	for i in _spray.size():
		var c: TrafficCar = _near[i] if i < _near.size() else null
		var much: float = clampf((c.driver.v - 6.0) / 24.0, 0.0, 1.0) if c and not c.loose and far[c] < 19600.0 and CarEffects.shown() and Surfaces.under(&"tarmac", c.global_position) == &"wet" else 0.0
		_spray[i].emitting = much > 0.0
		_spray[i].amount_ratio = 0.3 + 0.7 * much
		if much <= 0.0: continue
		var p: ParticleProcessMaterial = _spray[i].process_material
		p.direction = (Vector3.UP * 0.5 - c.global_basis.z * 0.8).normalized()      # the air drags it along behind the car
		p.initial_velocity_min = c.driver.v * 0.10
		p.initial_velocity_max = 1.0 + c.driver.v * 0.34

func _attend(dt: float, eye: Vector3) -> void:
	var ear_v := (eye - _ear) / dt
	if ear_v.length() > 140.0: ear_v = Vector3.ZERO      # the camera has jumped
	_ear = eye
	for v in voices: v.update(dt, eye, ear_v)
	for i in _beams.size():
		if not _beams[i].visible or i >= _near.size(): continue
		var c := _near[i]
		_beams[i].global_transform = c.global_transform * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-4.0)), Vector3(0, 0.75, -c.size.z * 0.5 - 0.15))
	for i in _spray.size():
		if _spray[i].emitting and i < _near.size(): _spray[i].global_position = _near[i].global_transform * Vector3(0, 0.25, _near[i].size.z * 0.42)

func spraying() -> int:
	return _spray.filter(func(p): return p.emitting).size()

## Metres in front of the player, along the lap in the direction the player drives.
func _ahead(s: float) -> float:
	return TrafficDriver.gap(_me.s, s, _facing(), _lap)

func _facing() -> int:
	if absf(_me.v) > 2.0: return 1 if _me.v > 0.0 else -1
	return 1 if -track.road_transform(_me.s).basis.z.dot(-player.global_basis.z) >= 0.0 else -1

func _forget(c: TrafficCar) -> void:
	var there := _ahead(c.driver.s)
	var left_behind := there < -150.0 and (c.driver.v * c.driver.way - _me.v) * _facing() < -5.0      # and it falls back further
	if there < FORGET.x and there > -FORGET.y and not left_behind: return
	if there < 0.0 and there > -900.0 and not hidden(c.global_position): return
	c.set_road(false)

## Everybody too near to where the player has just landed goes away.
func make_room() -> void:
	if player == null or not player.is_inside_tree(): return
	_find_player()
	for i in cars.size():
		if cars[i].on_road and cars[i].global_position.distance_to(player.global_position) < ROOM: cars[i].set_road(false)

## Puts one car that is off the road back on, if there is a place out of sight.
func _bring_one() -> void:
	var spare := cars.filter(func(c): return not c.on_road)
	_missing = spare.size()
	if spare.is_empty(): return
	var c: TrafficCar = spare.pick_random()
	var up := 0
	for o in cars: if o.on_road: up += o.driver.way
	var way := -signi(up) if up != 0 else [1, -1].pick_random() as int
	var speed := absf(_me.v)
	var facing := _facing()
	for attempt in 4:
		if attempt == 2 and absi(up) < 4: way = -way
		# a slow player meets cars from both sides, a fast one leaves those behind anyway
		var front := randf() < 0.6 + speed / 60.0
		if not front and way != facing: front = true          # from behind only those who follow
		var d := randf_range(AHEAD.x, AHEAD.y) if front else -randf_range(BEHIND.x, BEHIND.y)
		if front and way == facing and speed < 12.0 and randf() < 0.7: continue      # they would only drive away
		var s := fposmod(_me.s + d * facing, _lap)
		if not _empty(s, way, c.size.z): continue
		var lane := TrafficDriver.LANE * way
		if not hidden(track.road_transform(s + c.size.z * 0.5) * Vector3(lane, 0, 0)) or not hidden(track.road_transform(s - c.size.z * 0.5) * Vector3(lane, 0, 0)): continue
		c.place(track, s, way)
		c.driver.v = minf(c.driver.wish, _limit[way][int(s / STEP) % _radius.size()]) * (0.8 if _grip < 0.95 else 1.0) * 0.95
		var t := _things[cars.find(c)]
		t.s = s
		t.x = c.driver.side
		t.v = c.driver.v * way
		t.still = false
		t.there = true
		t.half_wide = c.size.x * 0.5
		t.half_long = c.size.z * 0.5
		return

func _empty(s: float, way: int, length: float) -> bool:
	for t in _things:
		if t.car and not t.car.on_road: continue
		var g := absf(TrafficDriver.gap(s, t.s, 1, _lap)) - t.half_long - length * 0.5
		if g < (70.0 if t.car == null or t.car.driver.way == way or t.car.driver.passing else 20.0): return false
	return true

## Whether the camera cannot see a car there: outside the picture, or behind a hill.
func hidden(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_squared_to(at) > DOT * DOT: return true
	var top := at + Vector3.UP * 1.6
	if not cam.is_position_in_frustum(top) and not cam.is_position_in_frustum(at): return true
	var look := PhysicsRayQueryParameters3D.create(cam.global_position, top, 1)
	return not get_world_3d().direct_space_state.intersect_ray(look).is_empty()
