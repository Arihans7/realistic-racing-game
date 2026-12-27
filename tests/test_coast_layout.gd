extends RefCounted
## The shape of the Coast lap, without scenery.
func run(t, _args) -> void:
	var c := CoastLayout.new()
	var full := c.length()
	t.check(full > 5700.0 and full < 6300.0, "lap is about 6 km (%.0f m)" % full)
	t.check(c.curve.sample_baked(0.0).distance_to(c.curve.sample_baked(full)) < 0.01, "the lap is closed")
	var pts: Array[Vector3] = []
	for i in int(full / 5.0): pts.append(c.curve.sample_baked(i * 5.0, true))
	var n := pts.size()
	var tight := 1e9
	var steep := 0.0
	for i in n:
		var a := pts[posmod(i - 2, n)]
		var b := pts[i]
		var d := pts[(i + 2) % n]
		var u := Vector2(b.x - a.x, b.z - a.z)
		var v := Vector2(d.x - b.x, d.z - b.z)
		tight = minf(tight, u.length() / maxf(absf(u.angle_to(v)), 1e-5))
		steep = maxf(steep, absf(d.y - a.y) / (u.length() + v.length()))
	t.check(tight >= 25.0, "no corner under 25 m radius (%.0f m)" % tight)
	t.check(tight <= 70.0, "at least one real braking corner (%.0f m)" % tight)
	t.check(steep <= 0.08, "steepest climb %.1f%% (8%% at most)" % (steep * 100))
	var close := 1e9
	for i in n:
		for j in range(i + 12, n):
			if n - (j - i) < 12: continue
			close = minf(close, Vector2(pts[i].x - pts[j].x, pts[i].z - pts[j].z).length())
	t.check(close >= 30.0, "separate parts of the lap stay apart (%.0f m)" % close)
	var lean := 0.0
	var jump := 0.0
	for i in int(full): 
		lean = maxf(lean, absf(tan(c.bank(i))))
		jump = maxf(jump, absf(c.bank(i + 1.0) - c.bank(i)))
	t.check(lean <= 0.0505 and lean > 0.03, "camber up to 5%% (%.1f%%)" % (lean * 100))
	t.check(jump < 0.004, "camber changes smoothly")
	t.near(CoastLayout.TUNNEL.y - CoastLayout.TUNNEL.x, 350.0, 0.01, "tunnel length")
	t.check(c.curve.sample_baked(CoastLayout.BEACH.x + 100.0).y < 8.0, "the beach stretch is low")
	var other := CoastLayout.new()
	t.check(other.curve.get_baked_points() == c.curve.get_baked_points(), "the same layout every time")
