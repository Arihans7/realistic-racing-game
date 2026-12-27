extends RefCounted
const H := 1.0 / 960.0

## `-- powertrain <car id>` checks one car, `-- powertrain rest` everything else, no argument does both.
func run(t, args) -> void:
	var part: String = args[0] if args.size() > 0 else "all"
	for id in CarSpec.IDS:
		if part != "all" and part != id: continue
		var spec := CarSpec.make(id)
		var peak := 0.0
		for rpm in range(int(spec.idle_rpm), int(spec.limiter_rpm), 25):
			peak = maxf(peak, spec.torque_at(rpm) * rpm * TAU / 60.0)
		t.near(peak / 745.7, spec.power_hp, 0.03, "%s peak power hp" % id)

		var p := Powertrain.new(spec)
		p.gear = 0
		for i in 960 * 3: p.step(H, 0.0, 0.0, 0.1)
		t.near(p.rpm, spec.idle_rpm, 0.15, "%s idles in neutral" % id)
		p.gear = 1
		for i in 960 * 2: p.step(H, 0.0, 0.0, 0.0001)
		t.near(p.rpm, spec.idle_rpm, 0.15, "%s does not stall stopped in gear" % id)
		p.gear = 0
		var top := 0.0
		for i in 960 * 4:
			p.step(H, 1.0, 0.0, 0.1)
			top = maxf(top, p.rpm)
		t.check(top < spec.limiter_rpm * 1.02 and top > spec.limiter_rpm * 0.95, "%s limiter holds at %d" % [id, top])

		# no gear hunting at any steady cruising speed
		var worst := 0
		for kmh in range(20, int(spec.top_speed_kmh), 10):
			var g := Powertrain.new(spec)
			g.gear = 3
			var v := kmh / 3.6
			var changes := 0
			var last := 3
			for i in 120 * 6:
				g.update_gearbox(1.0 / 120.0, 0.35, 0.0, v)
				for s in 8: g.step(H, 0.35, v / spec.wheel_radius, 0.0001)
				if i > 480 and g.gear != last: changes += 1
				last = g.gear
			worst = maxi(worst, changes)
		t.check(worst == 0, "%s holds its gear at steady speed" % id)

	if part != "all" and part != "rest":
		return
	var r := Powertrain.new(CarSpec.make(&"rally"))
	r.gear = 4
	var out := 4000.0 / 60.0 * TAU / r.ratio(4) # held at 4000 rpm under load
	r.omega_e = 4000.0 * TAU / 60.0
	for i in 96: r.step(H, 1.0, out, 0.0001)
	var early := r.boost
	for i in 1500: r.step(H, 1.0, out, 0.0001)
	t.check(early < 0.4 and r.boost > 0.8, "turbo lags (%.2f) then builds (%.2f)" % [early, r.boost])

	var b := Powertrain.new(CarSpec.make(&"gt"))
	b.gear = 2
	for i in 240: b.update_gearbox(1.0 / 120.0, 0.0, 1.0, 12.0)
	t.check(b.gear >= 1, "braking at speed never selects reverse")
	for i in 120: b.update_gearbox(1.0 / 120.0, 0.0, 1.0, 0.2)
	t.check(b.gear == -1, "holding brake when stopped selects reverse")
	for i in 120: b.update_gearbox(1.0 / 120.0, 1.0, 0.0, -0.2)
	t.check(b.gear == 1, "throttle selects first again")

	var w := Powertrain.new(CarSpec.make(&"gt"))   # wheels spinning on the limiter while the car hardly moves
	for i in 120 * 3:
		w.update_gearbox(1.0 / 120.0, 1.0, 0.0, 4.0)
		w.omega_e = 7400.0 * TAU / 60.0
		w.fuel_cut = true
	t.check(w.gear > 1, "a long wheelspin on the limiter changes up (gear %d)" % w.gear)
