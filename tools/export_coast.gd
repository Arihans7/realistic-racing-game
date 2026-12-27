extends SceneTree
## Writes the Coast lap as numbers for tools/bake_coast.py. -s tools/export_coast.gd -- <file.json>
func _init() -> void:
	var c := CoastLayout.new()
	var road := []
	for i in int(c.length()):
		var p := c.curve.sample_baked(i, true)
		var q := c.curve.sample_baked(fposmod(i + 1.0, c.length()), true)
		var d := Vector2(q.x - p.x, q.z - p.z).normalized()
		road.append([p.x, p.z, p.y, d.x, d.y, tan(c.bank(i))])
	var shore := []
	for s in CoastLayout.SHORE: shore.append([s.x, s.y])
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string(JSON.stringify({"road": road, "shore": shore, "seed": CoastLayout.SEED, "tunnel": [CoastLayout.TUNNEL.x, CoastLayout.TUNNEL.y], "beach": [CoastLayout.BEACH.x, CoastLayout.BEACH.y], "verge": CoastLayout.VERGE}))
	f.close()
	quit()
