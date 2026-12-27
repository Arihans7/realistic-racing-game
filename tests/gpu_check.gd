extends SceneTree
## Checks screen effects on the real graphics card with a small scene. -s tests/gpu_check.gd
var ok := true

func check(good: bool, what: String) -> void:
	ok = ok and good
	print("  ok    " if good else "  FAIL  ", what)

func grab() -> Image:
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func patch(img: Image, at: Vector2) -> float:
	var c := Vector2i(at * Vector2(img.get_size()))
	var sum := 0.0
	for y in range(-4, 5):
		for x in range(-4, 5): sum += img.get_pixel(c.x + x, c.y + y).get_luminance()
	return sum / 81.0

## The sharpest step between nearby pixels along the middle of one row: 1 for a clean black and white edge.
func contrast(img: Image, row: float) -> float:
	var y := int(img.get_height() * row)
	var most := 0.0
	for x in range(int(img.get_width() * 0.41), int(img.get_width() * 0.59)):
		most = maxf(most, absf(img.get_pixel(x, y).get_luminance() - img.get_pixel(x + 3, y).get_luminance()))
	return most

func _initialize() -> void:
	for i in 10: await process_frame
	var world := Node3D.new()
	root.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.5, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	we.compositor = Compositor.new()
	var ao := AmbientOcclusion.new()
	we.compositor.compositor_effects = [ao]
	world.add_child(we)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(60, 60)
	world.add_child(floor_mesh)
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	box.mesh.size = Vector3(4, 3, 4)
	box.position = Vector3(0, 1.5, -3)
	world.add_child(box)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0, 2.5, 6)
	cam.look_at(Vector3(0, 0.4, -1))
	cam.make_current()
	for i in 3: await process_frame
	var crease := cam.unproject_position(Vector3(0, 0, -0.85)) / Vector2(root.get_visible_rect().size)
	var open := cam.unproject_position(Vector3(4.5, 0, 0)) / Vector2(root.get_visible_rect().size)
	ao.enabled = false
	var off := await grab()
	ao.enabled = true
	var on := await grab()
	if OS.get_cmdline_user_args().size() > 0: on.save_jpg(OS.get_cmdline_user_args()[0] + "/ao.jpg", 0.9)
	check(patch(on, crease) < patch(off, crease) * 0.88, "the crease under a box darkens (%.3f to %.3f)" % [patch(off, crease), patch(on, crease)])
	check(absf(patch(on, open) - patch(off, open)) < patch(off, open) * 0.03, "open floor is unchanged (%.3f to %.3f)" % [patch(off, open), patch(on, open)])
	var worst := 0.0
	for i in range(int(on.get_height() * 0.58), int(on.get_height() * 0.98)):
		var x := on.get_width() / 5
		worst = maxf(worst, absf(on.get_pixel(x, i).get_luminance() - off.get_pixel(x, i).get_luminance()))
	check(worst < 0.012, "flat floor has no stripes (largest change %.3f)" % worst)
	# motion blur: a camera rushing past a striped floor, with a box that travels along
	var stripes := ShaderMaterial.new()
	stripes.shader = Shader.new()
	stripes.shader.code = "shader_type spatial; render_mode unshaded; varying vec3 w; void vertex() { w = VERTEX; } void fragment() { ALBEDO = vec3(step(0.5, fract(w.x * 0.45))); }"
	floor_mesh.material_override = stripes
	var card := ShaderMaterial.new()
	card.shader = Shader.new()
	card.shader.code = "shader_type spatial; render_mode unshaded; void fragment() { ALBEDO = vec3(step(0.5, fract(UV.x * 12.0))); }"
	box.material_override = card
	var blur := MotionBlur.new()
	we.compositor.compositor_effects = [blur]
	ao.enabled = false
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	root.scaling_3d_scale = 0.67
	var sharp := []
	for strength in [0.0, 1.0]:
		blur.strength = strength
		for i in 40:
			cam.position.x += 0.35
			box.position.x += 0.35
			if cam.position.x > 14.0:
				cam.position.x -= 28.0
				box.position.x -= 28.0
			await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if OS.get_cmdline_user_args().size() > 0: img.save_jpg(OS.get_cmdline_user_args()[0] + "/blur_%d.jpg" % strength, 0.9)
		sharp.append([contrast(img, 0.93), contrast(img, 0.42)])
	check(sharp[1][0] < sharp[0][0] * 0.6, "the floor rushing past is blurred (contrast %.3f to %.3f)" % [sharp[0][0], sharp[1][0]])
	check(sharp[1][1] > sharp[0][1] * 0.8, "the box moving with the camera stays sharp (contrast %.3f to %.3f)" % [sharp[0][1], sharp[1][1]])
	print("RESULT gpu_check: ", "passed" if ok else "FAILED")
	quit(0 if ok else 1)
