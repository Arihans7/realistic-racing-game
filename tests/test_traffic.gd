extends RefCounted
## Traffic. `-- traffic models`: the prepared cars.
const LENGTHS := {&"civic": 4.18, &"crown": 5.03, &"victoria": 5.38, &"prado": 4.76, &"van": 4.83, &"fuso": 5.40, &"bus": 11.97}
const KINDS := {"paint": 1, "chrome": 2, "lamp_front": 3, "lamp_rear": 4, "blink_left": 5, "blink_right": 6, "tyre": 8, "rim": 9}     # what UV.x says, see tools/prepare_traffic.py

func run(t, args) -> void:
	await call(args[0], t)

func models(t) -> void:
	for id in LENGTHS:
		var path := "res://assets/cars/traffic/%s.glb" % id
		if not ResourceLoader.exists(path):
			t.check(false, "%s: there is a model" % id)
			continue
		var m: Node3D = load(path).instantiate()
		var missing := ["Body", "Glass", "Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR", "Far"].filter(func(n): return m.find_child(n, true, false) == null)
		t.check(missing.is_empty(), "%s: all parts are there %s" % [id, missing])
		if not missing.is_empty(): continue
		var near := 0
		var wrong := 0
		var where := {}          # kind: box around it, in the car's space
		for n: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			var d := n.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = d[Mesh.ARRAY_VERTEX]
			var no: PackedVector3Array = d[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = d[Mesh.ARRAY_TEX_UV]
			var ix: PackedInt32Array = d[Mesh.ARRAY_INDEX]
			t.check(n.mesh.get_surface_count() == 1 and d[Mesh.ARRAY_COLOR] != null, "%s: %s is one piece with its colours" % [id, n.name])
			if n.name == &"Far":
				t.check(ix.size() / 3 < 6000, "%s: %d triangles from afar" % [id, ix.size() / 3])
				continue
			near += ix.size() / 3
			for i in range(0, ix.size(), 3):
				var face := (v[ix[i + 2]] - v[ix[i]]).cross(v[ix[i + 1]] - v[ix[i]])
				if face.length() < 2e-6: continue
				if minf(face.dot(no[ix[i]]), minf(face.dot(no[ix[i + 1]]), face.dot(no[ix[i + 2]]))) < -0.05 * face.length(): wrong += 1
				if n.name == &"Glass": continue
				var k := int(uv[ix[i]].x)
				var at: Vector3 = n.position + v[ix[i]]
				where[k] = where.get(k, AABB(at, Vector3.ZERO)).expand(at)
		t.check(near <= 45000, "%s: %d triangles near by" % [id, near])
		t.check(wrong < near / 1000, "%s: the shading follows the surface (%d faces do not)" % [id, wrong])
		var none := KINDS.keys().filter(func(k): return not where.has(KINDS[k]))
		t.check(none.is_empty(), "%s: every kind of surface is there %s" % [id, none])
		if not none.is_empty(): continue
		var body: AABB = m.find_child("Body", true, false).mesh.get_aabb()
		t.near(body.size.z, LENGTHS[id], 0.03, "%s: length" % id)
		t.check(absf(body.get_center().z) < 0.05 and absf(body.get_center().x) < 0.05, "%s: the origin is in the middle" % id)
		for c in ["FL", "FR", "RL", "RR"]:
			var w: MeshInstance3D = m.find_child("Wheel_" + c, true, false)
			var box: AABB = w.mesh.get_aabb()
			var round := absf(box.size.y - box.size.z) < 0.02 * box.size.y and absf(box.get_center().y) < 0.01 and absf(box.get_center().z) < 0.01
			t.check(round and absf(w.position.y + box.position.y) < 0.02 and signf(w.position.x) == (-1.0 if c[1] == "L" else 1.0) and signf(w.position.z) == (-1.0 if c[0] == "F" else 1.0), "%s: wheel %s turns round its hub and stands on the road (%s, %s)" % [id, c, w.position, box.size])
		t.check(where[3].end.z < -body.size.z * 0.25 and where[4].position.z > body.size.z * 0.25, "%s: headlamps in front, tail lamps behind" % id)
		for side in [[5, -1.0], [6, 1.0]]:
			var b: AABB = where[side[0]]
			t.check(b.position.z < -body.size.z * 0.3 and b.end.z > body.size.z * 0.3 and signf(b.position.x) == side[1] and signf(b.end.x) == side[1], "%s: indicators at both ends of side %d" % [id, side[1]])
		m.free()

## Rays from all sides at the near and the far model: how many hit only one of them (the outline), and how many stop more than 12 cm apart.
func alike(t) -> void:
	for id: StringName in TrafficCar.TYPES:
		var parts := TrafficCar.parts(id)
		var near := []
		for n in parts: if n != "Far": near.append([(parts[n][0] as Mesh).generate_triangle_mesh(), (parts[n][1] as Transform3D).affine_inverse()])
		var far := [[(parts.Far[0] as Mesh).generate_triangle_mesh(), (parts.Far[1] as Transform3D).affine_inverse()]]
		var box: AABB = (parts.Body[0] as Mesh).get_aabb()
		var lost := {}
		var edge := {}
		for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK, Vector3.DOWN]:
			var right := Vector3.UP.cross(way).normalized() if way != Vector3.DOWN else Vector3.RIGHT
			var up := way.cross(right).normalized().abs()
			var wide := absf(right.dot(box.size)) * 0.5
			var high := absf(up.dot(box.size)) * 0.5
			var middle := Vector3(0, box.end.y * 0.5, 0)
			if way != Vector3.DOWN: high = box.end.y * 0.5
			var hit := 0
			var bad := 0
			var outline := 0
			for i in 60:
				for k in 40:
					var from := middle + right * wide * ((i + 0.5) / 30.0 - 1.0) + up * high * ((k + 0.5) / 20.0 - 1.0) - way * 12.0
					var a := _strike(near, from, way)
					var b := _strike(far, from, way)
					if a < INF or b < INF:
						hit += 1
						if (a < INF) != (b < INF): outline += 1
						elif absf(a - b) > 0.12: bad += 1
			lost[way] = 100.0 * bad / hit
			edge[way] = 100.0 * outline / hit
		t.check(edge.values().max() < 3.0 and lost.values().max() < 12.0, "%s: from afar it has the same outline (%.1f %% off at most) and shape (%.1f %%)" % [id, edge.values().max(), lost.values().max()])

func _strike(meshes: Array, from: Vector3, way: Vector3) -> float:
	var best := INF
	for m in meshes:
		var hit: Dictionary = m[0].intersect_ray(m[1] * from, m[1].basis * way)
		if not hit.is_empty(): best = minf(best, (m[1].affine_inverse() * (hit.position as Vector3)).distance_to(from))
	return best

const LAP := 6000.0
const DT := 1.0 / 60.0

func driver(t) -> void:
	# alone
	var d := TrafficDriver.new(100.0, 1, 25.0)
	d.v = 5.0
	for i in 40 * 60: d.step(DT, [], [], LAP, 1.0)
	t.near(d.v, 25.0, 0.02, "alone it reaches the speed it wishes")
	t.check(d.s > 700.0 and d.side > 0.0, "and moves round the lap in its own lane")
	var against := TrafficDriver.new(100.0, -1, 25.0)
	against.v = 25.0
	for i in 10 * 60: against.step(DT, [], [], LAP, 1.0)
	t.check(against.s > LAP - 300.0 and against.side < 0.0, "a car going the other way crosses the seam (%.0f m) in the other lane" % against.s)

	# gaps
	var a := TrafficDriver.new(5990.0, 1, 20.0)
	var b := TrafficDriver.new(10.0, 1, 20.0)
	t.near(TrafficDriver.gap(a.s, b.s, 1, LAP), 20.0, 0.001, "the gap across the seam, with the lap")
	t.near(TrafficDriver.gap(b.s, a.s, -1, LAP), 20.0, 0.001, "and against it")
	t.near(TrafficDriver.gap(b.s, a.s, 1, LAP), -20.0, 0.001, "what is behind counts as less than nothing")

	# behind a slower one, which nobody can overtake because somebody always comes
	var slow := TrafficDriver.new(200.0, 1, 15.0)
	var fast := TrafficDriver.new(100.0, 1, 30.0)
	var least := INF
	for i in 60 * 60:
		slow.step(DT, [], [], LAP, 1.0)
		fast.step(DT, [_seen(fast, slow)], [{"gap": 60.0, "v": 20.0, "length": 4.5}], LAP, 1.0)
		least = minf(least, _seen(fast, slow).gap)
	var hold: float = _seen(fast, slow).gap
	t.check(least > 1.0 and absf(fast.v - 15.0) < 0.5 and hold / fast.v > 1.4 and hold / fast.v < 2.6, "behind a slower car it keeps its distance (%.1f s, never under %.1f m)" % [hold / fast.v, least])
	t.check(fast.side > 2.0, "and stays in its lane while somebody comes")

	# the one in front stops dead
	for grip: float in [1.0, 0.7]:
		var c := TrafficDriver.new(0.0, 1, 25.0)
		c.v = 25.0
		var gap := 2.0 + 25.0 * (1.5 if grip == 1.0 else 2.5)
		var stood := 1000.0
		var place := c.s + gap
		for i in 30 * 60:
			c.step(DT, [{"gap": place - c.s, "v": 0.0, "length": 4.5}], [{"gap": 60.0, "v": 20.0, "length": 4.5}], LAP, grip)
			stood = minf(stood, place - c.s)
		t.check(c.v < 0.1 and stood >= 1.9, "a car that stops dead in front of it: it stands %.1f m behind, grip %.1f" % [stood, grip])

	# weather
	var wet := TrafficDriver.new(0.0, 1, 25.0)
	for i in 60 * 60: wet.step(DT, [], [], LAP, 0.7)
	t.near(wet.v, 20.0, 0.03, "in rain and dust it wishes a fifth less speed")
	var lead := TrafficDriver.new(100.0, 1, 15.0)
	var rain := TrafficDriver.new(40.0, 1, 30.0)
	for i in 60 * 60:
		lead.v = 15.0
		lead.s = fposmod(lead.s + 15.0 * DT, LAP)
		rain.step(DT, [_seen(rain, lead)], [{"gap": 60.0, "v": 20.0, "length": 4.5}], LAP, 0.7)
	t.check(_seen(rain, lead).gap / 15.0 > 2.4, "and keeps a longer distance (%.1f s)" % (_seen(rain, lead).gap / 15.0))
	await _overtaking(t)

func _seen(from: TrafficDriver, other: TrafficDriver) -> Dictionary:
	return {"gap": TrafficDriver.gap(from.s, other.s, from.way, LAP) - (from.length + other.length) * 0.5, "v": other.v, "length": other.length}

func _overtaking(t) -> void:
	for way: int in [1, -1]:
		var slow := TrafficDriver.new(1000.0, way, 14.0)
		var fast := TrafficDriver.new(1000.0 - 60.0 * way, way, 28.0)
		var out := -1.0
		var signalled := 0.0
		var back := 0.0
		var past := -1.0
		var on := {-1: 0.0, 0: 0.0, 1: 0.0}
		for i in 60 * 60:
			slow.step(DT, [], [], LAP, 1.0)
			var g := _seen(fast, slow)
			fast.step(DT, [g] if g.gap > -8.0 else [], [], LAP, 1.0)
			if fast.blink != 0: on[fast.blink] += DT
			var over := fast.side * way < 1.5
			if over and out < 0.0:
				out = i * DT
				signalled = on[-1]
			if not over and out >= 0.0 and past < 0.0:
				past = i * DT
				back = on[1]
		t.check(out > 0.0 and past > out, "way %d: it overtakes a slower car when the road is free (out after %.1f s, back after %.1f s)" % [way, out, past])
		t.check(signalled >= 1.0 and back >= 1.0, "way %d: and indicates for a second before each move (%.1f s left, %.1f s right)" % [way, signalled, back])
		t.check(_seen(fast, slow).gap < -20.0 and absf(fast.side * way - TrafficDriver.LANE) < 0.1 and fast.blink == 0, "way %d: it ends in front, back in its lane" % way)
	# the other lane is needed for the whole manoeuvre and two seconds more
	for pair in [[250.0, false], [900.0, true]]:
		var slow := TrafficDriver.new(1000.0, 1, 14.0)
		var fast := TrafficDriver.new(970.0, 1, 26.0)
		fast.v = 14.0
		var far: float = pair[0]
		var went := false
		for i in 4 * 60:
			slow.step(DT, [], [], LAP, 1.0)
			fast.step(DT, [_seen(fast, slow)], [{"gap": far, "v": 22.0, "length": 4.5}], LAP, 1.0)
			went = went or fast.passing
		t.check(went == pair[1], "somebody coming %d m ahead: %s" % [far, "it goes" if pair[1] else "it waits"])
	# somebody comes after all, faster than anybody could know
	var slow := TrafficDriver.new(1000.0, 1, 18.0)
	var fast := TrafficDriver.new(975.0, 1, 27.0)
	fast.v = 18.0
	var comer := -1.0
	var worst := INF
	for i in 25 * 60:
		slow.step(DT, [], [], LAP, 1.0)
		var g := _seen(fast, slow)
		if comer < 0.0 and fast.side < -0.5: comer = 260.0
		if comer > 0.0: comer -= (fast.v + 45.0) * DT
		fast.step(DT, [g] if g.gap > -8.0 else [], [{"gap": comer, "v": 45.0, "length": 4.5}] if comer > 0.0 else [], LAP, 1.0)
		if comer < 0.0 and comer > -20.0 and worst == INF: worst = fast.side
	t.check(worst > 1.0 and worst < INF, "somebody comes at 160 km/h: it breaks off and is back in its lane when they meet (%.1f m right of the middle)" % worst)
	t.check(_seen(fast, slow).gap > 0.0 or fast.side > 2.0, "and drives into nobody on the way")
	# where it is forbidden
	for why: String in ["tunnel", "bend"]:
		var s2 := TrafficDriver.new(1000.0, 1, 14.0)
		var f2 := TrafficDriver.new(970.0, 1, 26.0)
		if why == "tunnel": f2.may_pass = false
		else: f2.radius = 240.0
		var went := false
		for i in 20 * 60:
			s2.step(DT, [], [], LAP, 1.0)
			f2.step(DT, [_seen(f2, s2)], [], LAP, 1.0)
			went = went or f2.side < 2.0
		t.check(not went, "it never overtakes in a %s" % why)
	var bent := TrafficDriver.new(0.0, 1, 30.0)
	bent.radius = 80.0
	for i in 40 * 60: bent.step(DT, [], [], LAP, 1.0)
	t.check(bent.v < 21.0 and bent.v > 12.0, "it takes a bend of 80 m at %.0f km/h" % (bent.v * 3.6))
	_round_a_wreck(t)
	_breaking_off(t)

func _round_a_wreck(t) -> void:
	for free: bool in [true, false]:
		var d := TrafficDriver.new(1000.0, 1, 25.0)
		d.v = 25.0
		var place := 1160.0
		var closest := INF      # metres left between the two while they overlap sideways
		for i in 60 * 60:
			var g := TrafficDriver.gap(d.s, place, 1, LAP) - 4.5
			d.step(DT, [{"gap": g, "v": 0.0, "length": 4.5, "still": true}] if g > -30.0 else [], [] if free else [{"gap": 60.0, "v": 20.0, "length": 4.5}], LAP, 1.0)
			if g > -9.0 and absf(d.side - TrafficDriver.LANE) < 2.1: closest = minf(closest, g if g > 0.0 else 0.0)
		if free: t.check(d.s > place + 300.0 and absf(d.side - TrafficDriver.LANE) < 0.1 and closest > 0.3, "a wreck in its lane: it goes round (%.1f m clear) and back into its lane" % closest)
		else: t.check(d.v < 0.1 and closest > 6.0, "and waits, far enough away to pull out later (%.1f m), while somebody comes" % closest)
	# from a standstill, once the other lane is free
	var d := TrafficDriver.new(1000.0, 1, 25.0)
	var closest := INF
	for i in 60 * 60:
		var g := TrafficDriver.gap(d.s, 1040.0, 1, LAP) - 4.5
		d.step(DT, [{"gap": g, "v": 0.0, "length": 4.5, "still": true}] if g > -30.0 else [], [] if i > 25 * 60 else [{"gap": 60.0, "v": 20.0, "length": 4.5}], LAP, 1.0)
		if g > -9.0 and absf(d.side - TrafficDriver.LANE) < 2.1: closest = minf(closest, g if g > 0.0 else 0.0)
	t.check(d.s > 1300.0 and closest > 0.3, "it pulls out round it from a standstill (%.1f m clear)" % closest)
	# somebody has stopped to let it through, others queue up behind them; then one comes who does not
	for rude: bool in [false, true]:
		var p := TrafficDriver.new(1000.0, 1, 25.0)
		var other := 90.0
		for i in 60 * 60:
			var g := TrafficDriver.gap(p.s, 1040.0, 1, LAP) - 4.5
			other -= p.v * DT + (20.0 * DT if rude and p.side < 0.0 and other > 25.0 else 0.0)
			p.step(DT, [{"gap": g, "v": 0.0, "length": 4.5, "still": true}] if g > -30.0 else [], [{"gap": other, "v": 0.0, "length": 4.5}, {"gap": other + 30.0, "v": 12.0, "length": 4.5}] if other > -9.0 else [], LAP, 1.0)
		t.check(p.s > 1100.0, "%s: it gets past the wreck (%.0f m on)" % ["let through" if not rude else "somebody drives up while it is beside", p.s - 1040.0])
	# hit by the player while it waits: nobody waits for it any more
	var hurt := TrafficDriver.new(1000.0, 1, 25.0)
	for i in 20 * 60: hurt.step(DT, [{"gap": 1040.0 - hurt.s, "v": 0.0, "length": 4.5, "still": true}], [{"gap": 60.0, "v": 20.0, "length": 4.5}], LAP, 1.0)
	var asked := hurt.pleading
	hurt.stop()
	t.check(asked and not hurt.pleading and not hurt.passing and hurt.v == 0.0, "a driver who was hit no longer asks to be let through")
	# out in the other lane behind the player, who drives the same way there
	var tail := TrafficDriver.new(1000.0, 1, 25.0)
	tail.v = 24.0
	tail.side = -3.0
	tail._move = TrafficDriver.Move.OUT
	var hardest := 0.0
	for i in 60:
		tail.step(DT, [{"gap": 3.0, "v": 20.0, "length": 4.5}], [{"gap": 50.0, "v": -30.0, "length": 4.5}], LAP, 1.0)
		hardest = minf(hardest, tail.accel)
	t.check(hardest > -4.0, "the player drives away in front of it in the other lane: no panic braking (%.1f m/s2)" % hardest)
	t.check(not tail._free([{"gap": 20.0, "v": -20.0, "length": 4.5}, {"gap": 90.0, "v": 25.0, "length": 4.5}], 4.0, 10.0), "and somebody who comes behind the player still counts")
	# the car beside it becomes a wreck while it is breaking off
	var mid := TrafficDriver.new(1000.0, 1, 25.0)
	mid.v = 7.0
	mid.side = 0.3
	mid._move = TrafficDriver.Move.IN
	for i in 60 * 60:
		var g := TrafficDriver.gap(mid.s, 1002.0, 1, LAP) - 4.5
		mid.step(DT, [{"gap": g, "v": 0.0, "length": 4.5, "still": true}] if g > -30.0 else [], [], LAP, 1.0)
	t.check(mid.s > 1200.0 and absf(mid.side - 3.0) < 0.1, "a car beside it is hit: it drives on (%.0f m)" % (mid.s - 1000.0))
	# one after the other, until it is no longer allowed: then back in before the next one
	var greedy := TrafficDriver.new(1000.0, 1, 26.0)
	greedy.v = 20.0
	greedy.side = -3.0
	greedy._move = TrafficDriver.Move.OUT
	greedy.may_pass = false
	var next := 1030.0
	for i in 12 * 60:
		next += 12.0 * DT
		greedy.step(DT, [{"gap": next - greedy.s - 4.5, "v": 12.0, "length": 4.5}], [], LAP, 1.0)
	t.check(greedy.side > 2.9 and greedy.s < next - 6.0, "where overtaking ends it goes back in behind the next one (%.0f m)" % (next - greedy.s))
	# standing in the middle on the way back into its lane: it must not stay there, for a car that stands cannot steer
	for how: Array in [["nose to nose with somebody who waits", -0.6, 1.25, {"gap": 2.0, "v": 0.0, "length": 4.5, "left": -3.95, "right": -2.05}],
			["in front of a wreck in the middle", -1.3, 0.95, {"gap": 10.0, "v": 0.0, "length": 4.5, "still": true, "left": -1.9, "right": -0.1}]]:
		var back := TrafficDriver.new(1000.0, 1, 25.0)
		back.side = how[1]
		back.wide = how[2]
		back._move = TrafficDriver.Move.IN
		var o: Dictionary = how[3]
		var from: float = o.gap
		var bumped := false
		for i in 40 * 60:
			o.gap = from - TrafficDriver.gap(1000.0, back.s, 1, LAP)
			back.step(DT, [], [o] if o.gap > -20.0 else [], LAP, 1.0)
			if o.gap < 0.0 and o.gap > -9.0 and back.side - back.wide < o.right and back.side + back.wide > o.left: bumped = true
		t.check(absf(back.side - 3.0) < 0.1 and back.s > 1100.0 and not bumped, "%s: it gets back into its lane (%.1f m right of the middle) and touches nobody" % [how[0], back.side])
	# a limit further on is somebody else's sum
	var slow := TrafficDriver.new(0.0, 1, 30.0)
	slow.limit = 12.0
	for i in 20 * 60: slow.step(DT, [], [], LAP, 1.0)
	t.near(slow.v, 12.0, 0.03, "it keeps to the speed the road allows")

## Somebody comes round the bend while it is still behind, level with or nearly past the slower car.
func _breaking_off(t) -> void:
	var scraped := []
	var met := []
	for level: float in [12.0, 8.0, 4.0, 1.0, -1.0, -3.0, -5.0, -7.0]:
		for speed: float in [14.0, 18.0, 23.0]:
			var slow := TrafficDriver.new(1000.0, 1, speed)
			slow.v = speed
			var fast := TrafficDriver.new(960.0, 1, 29.0)
			fast.v = speed
			var comer := -1.0
			for i in 40 * 60:
				slow.step(DT, [], [], LAP, 1.0)
				var g := _seen(fast, slow)
				if comer < 0.0 and fast.side < -2.5 and g.gap < level: comer = 200.0
				if comer > -50.0 and comer != -1.0: comer -= (fast.v + 22.0) * DT
				fast.step(DT, [g] if g.gap > -12.0 else [], [{"gap": comer, "v": 22.0, "length": 4.5}] if comer > -9.0 and comer != -1.0 else [], LAP, 1.0)
				g = _seen(fast, slow)
				if g.gap < 0.0 and g.gap > -9.0 and slow.side - fast.side < 1.95: scraped.append([level, speed])
				if comer != -1.0 and comer < 0.0 and comer > -9.0 and fast.side < -1.0: met.append([level, speed])
	t.check(scraped.is_empty(), "breaking off it never steers into the car beside it %s" % str(_once(scraped)))
	t.check(met.is_empty(), "and is out of the other lane when they meet %s" % str(_once(met)))
	# two close together, nowhere to go back in between
	var d := TrafficDriver.new(1000.0, 1, 27.0)
	d.v = 18.0
	var went := false
	for i in 15 * 60:
		d.step(DT, [{"gap": 25.0, "v": 18.0, "length": 4.5}, {"gap": 40.0, "v": 18.0, "length": 4.5}], [], LAP, 1.0)
		went = went or d.passing
	t.check(not went, "it does not overtake when there is no gap in front of the slower one")

func _once(all: Array) -> Array:
	var out := []
	for a in all: if not a in out: out.append(a)
	return out

## The Coast's road without the land.
class Lap extends Track:
	var layout := CoastLayout.new()
	func _init() -> void:
		curve = layout.curve
		spawn = road_transform(60.0)
	func bank(offset: float) -> float: return layout.bank(offset)
	func bend(offset: float) -> float: return layout.bend(offset)
	func tunnel() -> Vector2: return CoastLayout.TUNNEL

func _lap(t) -> Array:
	Components.clear()
	Components._on.erase(&"traffic")
	var lap := Lap.new()
	t.root.add_child(lap)
	var cam := Camera3D.new()
	cam.far = 9000.0
	lap.add_child(cam)
	cam.make_current()
	var player := Car.new()
	player.spec = CarSpec.make(&"gt")
	lap.add_child(player)
	player.set_physics_process(false)
	player.freeze = true
	var traffic := Traffic.new(lap)
	traffic.set_physics_process(false)      # the test moves time itself
	lap.add_child(traffic)
	await t.process_frame
	return [lap, traffic, player, cam]

func _place(all: Array, at: float, x := 3.0, up := 0.6, turned := 0.0) -> void:
	var road: Transform3D = all[0].road_transform(at)
	all[2].global_transform = road * Transform3D(Basis(Vector3.UP, turned), Vector3(x, up, 0))
	all[3].global_transform = road * Transform3D(Basis.IDENTITY, Vector3(x, up + 1.2, 6.0))

func _overlap(a: TrafficCar, b: TrafficCar, full: float) -> bool:
	return absf(TrafficDriver.gap(a.driver.s, b.driver.s, 1, full)) < (a.size.z + b.size.z) * 0.5 and absf(a.driver.side - b.driver.side) < (a.size.x + b.size.x) * 0.5

func road(t) -> void:
	seed(7)
	var all: Array = await _lap(t)
	var lap: Track = all[0]
	var traffic: Traffic = all[1]
	var full := lap.length()
	_place(all, 60.0)
	traffic.player = all[2]
	for i in 60 * 20: traffic.advance(1.0 / 120.0)
	var out := traffic.cars.filter(func(c): return c.on_road)
	t.check(traffic.cars.size() == Traffic.COUNT and Traffic.COUNT == 14 and out.size() == 14, "14 cars (%d on the road)" % out.size())
	var up: int = out.filter(func(c): return c.driver.way > 0).size()
	t.check(up >= 5 and up <= 9, "both ways: %d with the lap, %d against it" % [up, out.size() - up])
	var types := {}
	for c in traffic.cars: types[c.type] = true
	t.check(types.size() == 7, "all seven models are used")

	# three minutes along the lap; the player floats above the road, so that nobody has to brake
	var at := 60.0
	var was := {}
	var touched := 0
	var strayed := 0
	var early := []
	var seen := []
	var passes := {}
	var fewest := 99
	var around := 0.0
	var started := Time.get_ticks_usec()
	var spent := 0
	var present := {}
	for i in 180 * 120:
		at = fposmod(at + 38.0 / 120.0, full)
		_place(all, at, 3.0, 12.0)
		var before := Time.get_ticks_usec()
		traffic.advance(1.0 / 120.0)
		spent += Time.get_ticks_usec() - before
		for c: TrafficCar in traffic.cars:      # in the very tick it appears
			if c.on_road and not present.has(c) and i > 0 and c.global_position.distance_to(all[3].global_position) < Traffic.DOT and all[3].is_position_in_frustum(c.global_position): seen.append(snappedf(TrafficDriver.gap(at, c.driver.s, 1, full), 1.0))
			if c.on_road: present[c] = true
			else: present.erase(c)
		if i % 4 != 0: continue
		for c: TrafficCar in traffic.cars:
			if not c.on_road: continue
			var here := c.global_position
			var known: bool = was.has(c) and was[c].distance_to(here) < 10.0
			if not known and i > 0:
				var ahead := TrafficDriver.gap(at, c.driver.s, 1, full)
				if ahead > 0.0 and ahead < 349.0: early.append(snappedf(ahead, 1.0))
			was[c] = here
			if c.driver.passing: passes[c] = true
			elif absf(c.driver.side * c.driver.way - TrafficDriver.LANE) > 0.3: strayed += 1
			for o: TrafficCar in traffic.cars:
				if o.get_index() > c.get_index() and o.on_road and _overlap(c, o, full): touched += 1
		for c in was.keys(): if not c.on_road: was.erase(c)
		around += traffic.cars.filter(func(c): return c.on_road).size() / (180.0 * 30.0)
		fewest = mini(fewest, traffic.cars.filter(func(c): return c.on_road).size())
	t.check(touched == 0, "in three minutes no two drive into each other (%d)" % touched)
	t.check(strayed == 0, "each keeps to its right-hand lane when it is not overtaking")
	t.check(passes.size() >= 1, "%d of them overtook somebody" % passes.size())
	t.check(early.is_empty(), "none appears nearer than 350 m ahead %s" % str(early))
	t.check(seen.is_empty(), "none appears where the camera looks %s" % str(seen))
	t.check(around >= 12.0 and fewest >= 9, "the road never gets empty (%.1f cars on average, at least %d)" % [around, fewest])
	print("  traffic takes %.0f us a tick" % (spent / (180.0 * 120.0)))

	# across the road
	var c: TrafficCar = null
	for i in 120 * 60:
		traffic.advance(1.0 / 120.0)
		for k: TrafficCar in traffic.cars: if k.on_road and not k.driver.passing and k.driver.v > 15.0: c = k
		if c: break
	var place := fposmod(c.driver.s + 130.0 * c.driver.way, full)
	_place(all, place, 0.0, 0.6, PI / 2.0)
	traffic.make_room()
	var nearest := INF
	for i in 120 * 40:
		traffic.advance(1.0 / 120.0)
		for k: TrafficCar in traffic.cars:
			if k.on_road: nearest = minf(nearest, absf(TrafficDriver.gap(k.driver.s, place, 1, full)) - k.size.z * 0.5 - 1.0)
	t.check(c.on_road and c.driver.v < 0.1 and nearest > 1.5, "the player across the road stops them (%.1f m away)" % nearest)
	t.check(c.driver.braking, "they stand on the brake")

	# off and on
	Components.set_on(&"traffic", false)
	for i in 3: await t.physics_frame
	t.check(traffic.cars.is_empty() and t.get_nodes_in_group(&"traffic").is_empty(), "switched off, nothing remains to hit")
	Components.set_on(&"traffic", true)
	for i in 120 * 5: traffic.advance(1.0 / 120.0)
	t.check(t.get_nodes_in_group(&"traffic").size() == 14, "switched on, it comes back")
	lap.queue_free()

func game(t) -> void:
	Components.clear()
	var game = load("res://scenes/main.tscn").instantiate()
	t.root.add_child(game)
	await t.process_frame
	game.start(&"gt")
	for i in 240: await t.physics_frame
	var traffic: Traffic = game.track.traffic
	var there := func(): return traffic.cars.filter(func(c): return c.on_road)
	t.check(there.call().size() >= 10, "in the game: %d cars soon after the start" % there.call().size())
	t.check(Components.ids().has(&"traffic"), "F1 lists the traffic")
	var off := 0.0
	var space: PhysicsDirectSpaceState3D = game.track.get_world_3d().direct_space_state
	for c: TrafficCar in there.call():
		var q := PhysicsRayQueryParameters3D.create(c.global_position + Vector3.UP, c.global_position + Vector3.DOWN * 3.0, 1)
		var hit := space.intersect_ray(q)
		off = maxf(off, absf(hit.position.y - c.global_position.y) if hit else 9.0)
	t.check(off < 0.06, "they stand on the road (%.3f m off at most)" % off)
	game.load_car(&"rally")
	for i in 30: await t.physics_frame
	t.check(t.get_nodes_in_group(&"traffic").size() == 14 and traffic.player == game.car, "another car: still one set, and it knows the new car")
	var near: TrafficCar = there.call()[0]
	game.car.reset_to(near.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, 60.0)))
	game.reset_car()
	for i in 3: await t.physics_frame
	t.check(there.call().all(func(c): return c.global_position.distance_to(game.car.global_position) > 45.0), "after a reset nobody stands where the player lands")
	game.change_map(1)
	for i in 12: await t.process_frame
	t.check(t.get_nodes_in_group(&"traffic").is_empty(), "the proving ground has none")
	game.change_map(1)
	for i in 12: await t.process_frame
	t.check(t.get_nodes_in_group(&"traffic").size() == 14, "back on the Coast there is one set again")
	game.queue_free()

## A ring of 500 m radius on flat ground.
class Ring extends Track:
	const R := 500.0
	func _init() -> void:
		curve = Curve3D.new()
		for i in 17:
			var a := i * TAU / 16.0
			var along := Vector3(-sin(a), 0, cos(a)) * R * TAU / 48.0
			curve.add_point(Vector3(cos(a), 0, sin(a)) * R, -along, along)
		spawn = road_transform(0.0)
		var ground := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = WorldBoundaryShape3D.new()
		ground.add_child(shape)
		add_child(ground)
	func bend(_offset: float) -> float: return 1.0 / R

func _ring(t) -> Array:
	Components.clear()
	Components._on.erase(&"traffic")
	var ring := Ring.new()
	t.root.add_child(ring)
	var cam := Camera3D.new()
	ring.add_child(cam)
	cam.make_current()
	var player := Car.new()
	player.spec = CarSpec.make(&"gt")
	ring.add_child(player)
	var traffic := Traffic.new(ring)
	ring.add_child(traffic)
	await t.process_frame
	player.reset_to(ring.road_transform(0.0).translated_local(Vector3(9.0, 0, 0)))      # beside the road
	traffic.player = player
	return [ring, traffic, player, cam]

func crash(t) -> void:
	seed(3)
	for id: StringName in [&"civic", &"prado", &"bus"]:
		var all: Array = await _ring(t)
		var traffic: Traffic = all[1]
		var player: Car = all[2]
		var c: TrafficCar = traffic.cars.filter(func(k): return k.type == id)[0]
		for k in traffic.cars: k.set_road(false)
		c.place(all[0], 200.0, 1)
		c.driver.v = 0.0
		c.driver.wish = 0.01
		for i in 8: await t.physics_frame
		player.reset_to(c.global_transform.translated_local(Vector3(0.2, 0, 14.0)))
		var way := -c.global_basis.z
		player.linear_velocity = way * 80.0 / 3.6
		for w in player.wheels: w.omega = 80.0 / 3.6 / player.spec.wheel_radius
		player.powertrain.gear = 3
		var before := 0.0
		var stood := c.global_position
		for i in 240:
			before = player.linear_velocity.dot(way)
			await t.physics_frame
			if c.loose: break
		t.check(c.loose and not c.freeze, "%s: it is let go when it is hit" % id)
		var rolled := c.linear_velocity.dot(way) * c.mass
		for i in 12:      # until they touch
			await t.physics_frame
			if player.linear_velocity.dot(way) < before - 1.0: break
		var mine := player.linear_velocity.dot(way)
		var its := c.linear_velocity.dot(way)
		var lost := before - mine
		var expected := before * c.mass / (c.mass + player.mass)
		t.near(lost, expected, 0.25, "%s: the player slows as both weights say (m/s)" % id)
		t.check(its > 0.5 and its <= before * 1.1, "%s: it is pushed away (%.1f m/s)" % [id, its])
		var sum := (mine * player.mass + its * c.mass) / (before * player.mass + rolled)
		t.check(sum < 1.01 and sum > 0.90, "%s: no momentum out of nowhere (%.2f of it left)" % [id, sum])
		player.brake = 1.0
		for i in 540: await t.physics_frame
		t.check(c.linear_velocity.length() < 0.2 and c.global_position.distance_to(stood) > 1.0 and absf(c.global_position.y) < 0.12 and c.global_basis.y.y > 0.95, "%s: it comes to rest on its wheels (%.1f m further on, %.2f m high)" % [id, c.global_position.distance_to(stood), c.global_position.y])
		t.check(player.global_position.y < 1.5 and player.global_basis.y.y > 0.9, "%s: the player can drive on" % id)
		all[0].queue_free()
		await t.process_frame
	await _head_on(t)
	await _manners(t)
	await _wreck(t)

## 300 km/h into somebody who comes the other way: a light car, a tall one, the bus.
func _head_on(t) -> void:
	for how: Array in [[&"civic", 0.0], [&"prado", -0.5], [&"bus", 0.3]]:
		var all: Array = await _ring(t)
		var traffic: Traffic = all[1]
		var player: Car = all[2]
		var c: TrafficCar = traffic.cars.filter(func(k): return k.type == how[0])[0]
		for k in traffic.cars: k.set_road(false)
		player.reset_to(all[0].road_transform(100.0).translated_local(Vector3(-3.0 + how[1], 0, 0)))
		player.linear_velocity = -player.global_basis.z * 300.0 / 3.6
		for w in player.wheels: w.omega = 300.0 / 3.6 / player.spec.wheel_radius
		player.powertrain.gear = 6
		traffic.make_room()
		c.place(all[0], 138.0, -1)
		c.driver.v = 20.0
		var fastest := 0.0
		var highest := 0.0
		var through := false
		for i in 600:
			await t.physics_frame
			if i > 20: player.brake = 1.0
			fastest = maxf(fastest, c.linear_velocity.length() if c.loose else 0.0)
			highest = maxf(highest, maxf(player.global_position.y, c.global_position.y))
			if not c.loose and i > 200: through = true
		t.check(c.loose and not through, "300 km/h into the %s: they meet, nobody passes through" % how[0])
		t.check(fastest < 110.0 and highest < 9.0, "%s: no explosion (%.0f m/s, %.1f m high)" % [how[0], fastest, highest])
		t.check(player.global_position.is_finite() and player.global_position.y > -0.5 and player.global_position.y < 2.5, "%s: the player is still in the world (%.1f m high)" % [how[0], player.global_position.y])
		all[0].queue_free()
		await t.process_frame

## Metres between two boxes seen from above; less than 0 when they overlap.
func _between(a: Node3D, half_a: Vector2, b: Node3D, half_b: Vector2) -> float:
	var d := Vector2(b.global_position.x - a.global_position.x, b.global_position.z - a.global_position.z)
	var u := Vector2(-a.global_basis.z.x, -a.global_basis.z.z).normalized()
	var w := Vector2(-b.global_basis.z.x, -b.global_basis.z.z).normalized()
	var most := -INF
	for axis: Vector2 in [u, u.orthogonal(), w, w.orthogonal()]:
		var reach := absf(u.dot(axis)) * half_a.y + absf(u.orthogonal().dot(axis)) * half_a.x + absf(w.dot(axis)) * half_b.y + absf(w.orthogonal().dot(axis)) * half_b.x
		most = maxf(most, absf(d.dot(axis)) - reach)
	return most

## The player squeezes past somebody: a miss is a miss, a touch is a touch.
func near(t) -> void:
	for how: Array in [[300.0, -1], [130.0, -1], [250.0, 1]]:
		for clear: float in [0.25, 0.8, -0.4]:
			var all: Array = await _ring(t)
			var traffic: Traffic = all[1]
			var player: Car = all[2]
			var c: TrafficCar = traffic.cars.filter(func(k): return k.type == &"civic")[0]
			var half := Vector2(player.spec.size.x, player.spec.size.z) * 0.5
			var x: float = 3.0 * how[1] - how[1] * (clear + (c.size.x + player.spec.size.x) * 0.5)
			player.reset_to(all[0].road_transform(100.0).translated_local(Vector3(x, 0, 0)))
			player.linear_velocity = -player.global_basis.z * how[0] / 3.6
			for w in player.wheels: w.omega = how[0] / 3.6 / player.spec.wheel_radius
			player.powertrain.gear = 6
			for k in traffic.cars: k.set_road(false)
			c.place(all[0], 100.0 + (14.0 if how[1] < 0 else 8.0), how[1])      # near, for the road bends and the player does not
			c.driver.v = 20.0
			var least := INF
			for i in 60:
				await t.physics_frame
				for k in traffic.cars: if k != c: k.set_road(false)
				if not c.loose: least = minf(least, _between(player, half, c, Vector2(c.size.x, c.size.z) * 0.5))
			var what := "%d km/h, %s" % [how[0], "head on" if how[1] < 0 else "from behind"]
			if clear > 0.0: t.check(not c.loose and least > 0.0 and least < clear + 0.5, "%s: passed with %.2f m to spare it drives on" % [what, least])
			else: t.check(c.loose, "%s: touched it is let go" % what)
			all[0].queue_free()
			await t.process_frame

## Near a wreck nobody overtakes those who make way, and nobody drives up to the nose of one who comes round it.
func _manners(t) -> void:
	var all: Array = await _ring(t)
	var ring: Track = all[0]
	var traffic: Traffic = all[1]
	traffic.set_physics_process(false)
	all[2].freeze = true
	all[2].set_physics_process(false)
	all[2].global_transform = ring.road_transform(300.0).translated_local(Vector3(9, 0.5, 0))      # nearby, or the wreck is cleared away
	all[3].global_transform = ring.road_transform(300.0).translated_local(Vector3(9, 2, 4))
	var of := func(id): return traffic.cars.filter(func(k): return k.type == id)[0]
	var wreck: TrafficCar = of.call(&"civic")
	var slow: TrafficCar = of.call(&"van")
	var quick: TrafficCar = of.call(&"crown")
	var wide: TrafficCar = of.call(&"fuso")
	var tick := func(secs: float, who: Array, each: Callable):
		for i in int(secs * 120.0):
			for k in traffic.cars: if k.on_road and not k in who: k.set_road(false)
			traffic.advance(1.0 / 120.0)
			each.call()
	for thing in traffic._things: thing.there = true      # placed by hand
	for there: bool in [false, true]:
		for k in traffic.cars: k.set_road(false)
		if there:
			wreck.place(ring, 420.0, 1)
			wreck.release()
			wreck.freeze = true
		slow.place(ring, 120.0, 1)
		slow.driver.wish = 12.0
		slow.driver.v = 12.0
		quick.place(ring, 100.0, 1)
		quick.driver.wish = 26.0
		quick.driver.v = 12.0
		var went := [false]
		tick.call(14.0, [slow, quick] + ([wreck] if there else []), func(): went[0] = went[0] or quick.driver.side < 1.0)
		t.check(went[0] != there, "a slow car in front, %s: %s" % ["a wreck further on" if there else "a free road", "it stays behind" if there else "it overtakes"])
	for k in traffic.cars: k.set_road(false)
	wreck.place(ring, 53.0, 1)
	wreck.release()
	wreck.freeze = true
	wide.place(ring, 60.0, 1)
	wide.driver.side = -1.9
	wide.driver.wish = 0.01
	wide.driver._move = TrafficDriver.Move.IN
	wide.driver.passing = true
	quick.place(ring, 160.0, -1)
	all[2].global_transform = ring.road_transform(100.0).translated_local(Vector3(9, 0.5, 0))
	quick.driver.v = 15.0
	tick.call(20.0, [wide, quick, wreck], func():      # stuck there
		wide.driver.side = -1.9
		wide.driver.v = 0.0)
	var left: float = absf(TrafficDriver.gap(wide.driver.s, quick.driver.s, 1, ring.length())) - (wide.size.z + quick.size.z) * 0.5
	t.check(quick.driver.v < 0.1 and left > 6.0, "somebody comes round a wreck: it leaves them room to steer back (%.1f m)" % left)
	ring.queue_free()
	await t.process_frame

func round_wreck(t) -> void: await _round(t, false)
func round_player(t) -> void: await _round(t, true)

## Something stands on the road at all sorts of places and angles: nobody drives through it, and who can gets past.
func _round(t, by_player: bool) -> void:
	for x: float in [0.5, 1.0, 1.5, 2.2, 3.0]:
		for turned: float in [0.0, 0.6, PI / 2.0]:
			seed(5)
			var all: Array = await _ring(t)
			var ring: Track = all[0]
			var traffic: Traffic = all[1]
			var player: Car = all[2]
			player.freeze = true
			player.set_physics_process(false)
			traffic.set_physics_process(false)
			all[3].global_transform = ring.road_transform(0.0).translated_local(Vector3(9, 2, 4))
			for k in traffic.cars: k.set_road(false)
			var at := ring.road_transform(60.0) * Transform3D(Basis(Vector3.UP, turned), Vector3(x, 0, 0))
			var body: Node3D = player
			var half := Vector2(player.spec.size.x, player.spec.size.z) * 0.5
			if by_player: player.global_transform = at.translated(Vector3.UP * 0.5)
			else:
				var c := traffic.cars[0]
				c.place(ring, 60.0, 1)
				c.release()
				c.freeze = true
				c.global_transform = at
				body = c
				half = Vector2(c.size.x, c.size.z) * 0.5
			var least := INF
			var hit := {}
			var was := {}
			var got := {1: 0, -1: 0}
			for i in 120 * 45:
				traffic.advance(1.0 / 120.0)
				if i % 4: continue
				for k: TrafficCar in traffic.cars:
					if k == body or not k.on_road: continue
					if k.loose:
						hit[k] = k.type
						k.set_road(false)
						continue
					var g: float = TrafficDriver.gap(60.0, k.driver.s, k.driver.way, ring.length())
					if was.get(k, 99.0) < 0.0 and g >= 0.0 and g < 20.0: got[k.driver.way] += 1
					was[k] = g
					if absf(g) < 20.0: least = minf(least, _between(body, half, k, Vector2(k.size.x, k.size.z) * 0.5))
			var who := "%s %.1f m right of the middle, turned by %d degrees" % ["player" if by_player else "wreck", x, roundi(rad_to_deg(turned))]
			t.check(least > 0.05 and hit.is_empty(), "%s: nobody touches it (%.2f m at least, %s)" % [who, least, hit.values()])
			if x >= 1.0: t.check(got[1] >= 1 and got[-1] >= 1, "%s: %d get past it, %d the other way" % [who, got[1], got[-1]])
			ring.queue_free()
			await t.process_frame

## On the real lap, where nobody may overtake: a wreck is passed there too, and nobody waits for one who does not go.
func closed(t) -> void:
	for at: float in [3000.0, 1700.0]:
		seed(1)
		var all: Array = await _lap(t)
		var lap: Track = all[0]
		var traffic: Traffic = all[1]
		_place(all, at - 40.0, 9.0)
		await t.physics_frame      # until then the tunnel and the hills hide nobody
		traffic.player = all[2]
		var c := traffic.cars[0]
		c.set_road(false)
		c.place(lap, at, 1)
		c.release()
		c.freeze = true
		var got := {1: 0, -1: 0}
		var was := {}
		var stood := {}
		var longest := {1: 0.0, -1: 0.0}
		var through := 0
		for i in 120 * 120:
			traffic.advance(1.0 / 120.0)
			if i % 4: continue
			for k: TrafficCar in traffic.cars:
				if k == c or not k.on_road: continue
				var g: float = TrafficDriver.gap(at, k.driver.s, k.driver.way, lap.length())
				if was.get(k, 99.0) < 0.0 and g >= 0.0 and g < 20.0: got[k.driver.way] += 1
				was[k] = g
				if absf(g) < 12.0 and _between(c, Vector2(c.size.x, c.size.z) * 0.5, k, Vector2(k.size.x, k.size.z) * 0.5) < 0.0: through += 1
				stood[k] = stood.get(k, 0.0) + 4.0 / 120.0 if k.driver.v < 0.5 and g < 0.0 else 0.0
				longest[k.driver.way] = maxf(longest[k.driver.way], stood[k])
		var where := "wreck in the %s" % ("tunnel" if at < 2000.0 else "bends")
		t.check(got[1] >= 3 and through == 0, "%s: %d get past it in two minutes, nobody through it" % [where, got[1]])
		t.check(got[-1] >= 3 and longest[-1] < 25.0, "%s: %d come the other way, none stands longer than %.0f s" % [where, got[-1], longest[-1]])
		lap.queue_free()
		await t.process_frame

func _wreck(t) -> void:
	var all: Array = await _ring(t)
	var ring: Track = all[0]
	var traffic: Traffic = all[1]
	var player: Car = all[2]
	var cam: Camera3D = all[3]
	var full := ring.length()
	player.freeze = true
	player.set_physics_process(false)
	traffic.set_physics_process(false)
	cam.global_transform = ring.road_transform(0.0).translated_local(Vector3(9, 2, 4))
	var c: TrafficCar = traffic.cars[0]
	for k in traffic.cars: k.set_road(false)
	c.place(ring, 60.0, 1)
	c.release()
	c.linear_velocity = Vector3.ZERO
	for i in 60: await t.physics_frame
	# the others arrive
	var round_it := {}
	var bumped := 0
	var side := {}
	for i in 120 * 100:
		traffic.advance(1.0 / 120.0)
		if i % 4 != 0: continue
		for k: TrafficCar in traffic.cars:
			if k == c or not k.on_road: continue
			var g := TrafficDriver.gap(60.0, k.driver.s, 1, full)
			if absf(g) < (k.size.z + c.size.z) * 0.5 and absf(k.driver.side - 3.0) < (k.size.x + c.size.x) * 0.5: bumped += 1
			if k.driver.way > 0:
				if g < 0.0 and g > -40.0: side[k] = true
				elif g > 8.0 and g < 60.0 and side.has(k): round_it[k] = true
	t.check(c.loose and c.on_road, "the wreck lies there while the player is near")
	t.check(round_it.size() >= 3 and bumped == 0, "%d cars got round it in 100 s and nobody drove into it" % round_it.size())
	# the player drives on
	_place(all, 250.0, 9.0)
	for i in 30: traffic.advance(1.0 / 120.0)
	t.check(not c.loose or not c.on_road, "150 m behind the player the wreck is cleared away")
	for i in 120 * 20: traffic.advance(1.0 / 120.0)
	t.check(traffic.cars.all(func(k): return k.on_road and not k.loose and k.freeze), "and drives again somewhere else")
	ring.queue_free()

func life(t) -> void:
	seed(11)
	Weather.falling = 0.0
	Weather.blowing = 0.0
	Surfaces.set_weather(0.0, 0.0, PackedVector3Array())
	var all: Array = await _ring(t)
	var ring: Track = all[0]
	var traffic: Traffic = all[1]
	var player: Car = all[2]
	var cam: Camera3D = all[3]
	player.freeze = true
	player.set_physics_process(false)
	traffic.set_physics_process(false)
	cam.global_transform = ring.road_transform(0.0).translated_local(Vector3(9, 2, 4))
	var tick := func(secs: float, each := Callable()):
		for i in int(secs * 120.0):
			traffic.advance(1.0 / 120.0)
			if each.is_valid(): each.call()
	tick.call(20.0)
	var out := func() -> Array: return traffic.cars.filter(func(c): return c.on_road)

	# lamps
	var wrong := [0, 0]
	var blinks := {}
	tick.call(20.0, func():
		for c: TrafficCar in out.call():
			if c.driver.braking != (c.lit.y >= 1.0): wrong[0] += 1
			if c.driver.blink == 0 and c.lit.z + c.lit.w > 0.0 and not c.loose: wrong[1] += 1)
	t.check(wrong[0] <= 40, "brake lamps are on while braking and only then")
	t.check(wrong[1] == 0, "indicators only while indicating")
	t.check(out.call().all(func(c): return c.lit.x == 0.0), "no headlamps on a clear day")
	var c: TrafficCar = out.call()[0]
	for side: int in [-1, 1]:
		c.driver.blink = 0
		c.lamps(0.0, false)      # it may have been indicating just now
		c.driver.blink = side
		var n := 0
		var was := 0.0
		var other := 0.0
		for i in 480:
			c.driver.blink = side
			c.lamps(1.0 / 120.0, false)
			var on: float = c.lit.z if side < 0 else c.lit.w
			other += c.lit.w if side < 0 else c.lit.z
			if on > 0.5 and was <= 0.5: n += 1
			was = on
		t.check(n == 6 and other == 0.0, "the %s indicator blinks 1.5 times a second (%d in 4 s)" % ["left" if side < 0 else "right", n])
	c.driver.blink = 0
	Weather.falling = 1.0
	Surfaces.set_weather(1.0, 0.0, PackedVector3Array())
	tick.call(1.0)
	t.check(out.call().all(func(k): return k.lit.x == 1.0 and k.lit.y > 0.0), "headlamps and tail lamps in the rain")
	var lamps := traffic.find_children("*", "SpotLight3D", true, false).filter(func(l): return l.visible)
	t.check(lamps.size() <= 2 and lamps.size() >= 1, "at most two of them light up the road (%d)" % lamps.size())
	var near: Array = out.call()
	near.sort_custom(func(a, b): return a.global_position.distance_squared_to(cam.global_position) < b.global_position.distance_squared_to(cam.global_position))
	t.check(lamps.all(func(l): return l.global_position.distance_to(near[0].global_position) < 8.0 or l.global_position.distance_to(near[1].global_position) < 8.0), "those of the two nearest")

	# spray
	cam.global_transform = near[0].global_transform.translated_local(Vector3(3, 2, 8))
	tick.call(0.1)
	t.check(traffic.spraying() >= 1 and traffic.spraying() <= 4, "their wheels throw up spray (%d)" % traffic.spraying())
	Weather.falling = 0.0
	Surfaces.set_weather(0.0, 0.0, PackedVector3Array())
	tick.call(0.1)
	t.check(traffic.spraying() == 0, "not on a dry road")
	Weather.blowing = 1.0
	tick.call(1.0)
	t.check(out.call().all(func(k): return k.lit.x == 1.0), "headlamps in a dust storm")
	Weather.blowing = 0.0

	# sound
	tick.call(0.5)
	near = out.call()
	near.sort_custom(func(a, b): return a.global_position.distance_squared_to(cam.global_position) < b.global_position.distance_squared_to(cam.global_position))
	var heard: Array = traffic.voices.filter(func(v): return v.car != null).map(func(v): return v.car)
	t.check(heard.size() == 5 and near.slice(0, 4).all(func(k): return k in heard), "the nearest five are heard (%d)" % heard.size())
	t.check(traffic.voices.all(func(v): return v.car == null or v.global_position.distance_to(v.car.global_position) < 4.0), "each where its car is")

	# the player blocks the road
	for k: TrafficCar in out.call(): if k.driver.v > 15.0 and not k.driver.passing: c = k
	var place := fposmod(c.driver.s + 110.0 * c.driver.way, ring.length())
	player.global_transform = ring.road_transform(place) * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.6, 0))
	cam.global_transform = ring.road_transform(place).translated_local(Vector3(9, 2, 4))
	traffic.make_room()
	var stood := {}
	var first := [-1.0]
	tick.call(25.0, func():
		for k in traffic.cars: stood[k] = stood.get(k, 0.0) + 1.0 / 120.0 if k.on_road and k.driver.v < 0.5 else 0.0
		if first[0] < 0.0 and traffic.voices.any(func(v): return v.honking()): first[0] = stood.values().max())
	t.check(first[0] >= 2.9 and first[0] < 8.0, "after %.1f s of standing somebody sounds the horn" % first[0])

	# hazard lights
	c.release()
	var both := [0, 0]
	tick.call(4.0, func():
		if c.lit.z > 0.5 and c.lit.w > 0.5: both[0] += 1
		if c.lit.z != c.lit.w: both[1] += 1)
	t.check(both[0] > 200 and both[0] < 280 and both[1] == 0, "a car that was hit blinks on both sides")
	ring.queue_free()
	await t.process_frame

	# the tunnel
	all = await _lap(t)
	traffic = all[1]
	_place(all, 1500.0)
	traffic.player = all[2]
	c = traffic.cars[0]
	for k in traffic.cars: k.set_road(false)
	c.place(all[0], 1700.0, 1)
	for i in 30: traffic.advance(1.0 / 120.0)
	t.check(c.lit.x == 1.0, "headlamps in the tunnel")
	c.place(all[0], 1000.0, 1)
	for i in 30: traffic.advance(1.0 / 120.0)
	t.check(c.lit.x == 0.0, "and none before it")
	all[0].queue_free()
