extends SceneTree
## godot --path . --windowed -s tests/sun_check.gd -- <picture.jpg> [coast]
## Looks straight at where the sunlight comes from; the sky photo's sun must be in the middle of the picture.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("SUN not checked: give a file name for the picture")
		quit(1)
		return
	var coast := args.size() > 1 and args[1] == "coast"
	var track: Track = CoastMap.new() if coast else TestTrack.new()
	root.add_child(track)
	var cam := Camera3D.new()
	cam.fov = 60
	root.add_child(cam)
	cam.position = Vector3(0, 3, 0) if not coast else Vector3(-60, 120, -1200)
	await process_frame
	if coast:   # clouds may cover the sun, and its glint on the sea is brighter than the disc
		for id in [&"volumetric_clouds", &"wave_shader"]: Components.set_on(id, false)
	var to_sun: Vector3 = track.light.sun.global_basis.z
	cam.look_at(cam.position + to_sun, Vector3.UP)
	cam.make_current()
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_jpg(args[0], 0.9)
	img.resize(33, 33, Image.INTERPOLATE_LANCZOS)
	var best := Vector2i.ZERO
	for y in 33:
		for x in 33:
			if img.get_pixel(x, y).get_luminance() > img.get_pixel(best.x, best.y).get_luminance(): best = Vector2i(x, y)
	var ok := (best - Vector2i(16, 16)).length() < 4.0
	print("SUN ", "ok" if ok else "WRONG", " brightest at ", best, " of 33, middle is 16; sun height ", snappedf(rad_to_deg(asin(to_sun.y)), 0.1), " deg")
	quit(0 if ok else 1)
