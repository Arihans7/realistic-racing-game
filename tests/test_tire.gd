extends RefCounted

func run(t, _args) -> void:
	var spec := CarSpec.make(&"supercar")
	var dry := Surfaces.get_surface(&"tarmac")
	var load := 4000.0
	var limit := TireModel.peak_mu(load, spec, dry) * load
	t.check(TireModel.force(0, 0, load, spec, dry).length() < 0.001, "no slip, no force")
	t.check(TireModel.force(0.1, 0.1, 0.0, spec, dry).length() < 0.001, "no load, no force")
	var a := TireModel.force(0.05, 0.03, load, spec, dry)
	var b := TireModel.force(-0.05, -0.03, load, spec, dry)
	t.check((a + b).length() < 0.01 and a.x > 0 and a.y > 0, "force is odd in slip")
	var highest := 0.0
	for k in range(-40, 41):
		for s in range(-40, 41):
			highest = maxf(highest, TireModel.force(k * 0.05, s * 0.05, load, spec, dry).length())
	t.check(highest <= limit * 1.0001, "never above the grip limit")
	var best := 0.0
	var best_k := 0.0
	for i in range(1, 400):
		var f := TireModel.force(i * 0.001, 0, load, spec, dry).x
		if f > best:
			best = f
			best_k = i * 0.001
	t.near(best_k, dry.peak_k, 0.03, "grip peaks at the right slip")
	t.near(best, limit, 0.01, "peak equals the grip limit")
	t.check(TireModel.force(0.15, 0.08, load, spec, dry).y < TireModel.force(0, 0.08, load, spec, dry).y * 0.8, "wheelspin costs cornering grip")
	var last := 99.0
	for id in [&"tarmac", &"wet", &"gravel", &"grass", &"mud"]:
		var mu := TireModel.peak_mu(load, spec, Surfaces.get_surface(id))
		t.check(mu < last, "%s grip %.2f is below the previous surface" % [id, mu])
		last = mu
	t.check(TireModel.peak_mu(8000, spec, dry) < TireModel.peak_mu(4000, spec, dry), "grip per kilo falls as load rises")
	t.check(Surfaces.get_surface(&"nonsense") == dry, "unknown surface falls back to tarmac")
