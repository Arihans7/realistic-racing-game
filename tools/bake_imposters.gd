extends SceneTree
## Photographs each tree from eight sides, once for colour and once for surface direction. Needs a real window.
## godot --path . -s tools/bake_imposters.gd
const CELL := 512

func _initialize() -> void:
	for i in 3: await process_frame
	for id in [&"tree_a", &"tree_b"]:
		var k: Dictionary = Scatter.KINDS[id]
		var mesh: Mesh = Scatter.meshes(k.model, k)[0]
		var box := mesh.get_aabb()
		var wide := 2.0 * maxf(Vector2(box.position.x, box.position.z).length(), Vector2(box.end.x, box.end.z).length())
		var size := maxf(minf(wide, maxf(box.size.x, box.size.z) * 1.12), box.size.y) * 1.02
		var middle := box.position.y + box.size.y * 0.5
		var view := SubViewport.new()
		view.size = Vector2i(CELL * 4, CELL * 2)
		view.transparent_bg = true
		view.own_world_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		view.msaa_3d = Viewport.MSAA_4X
		root.add_child(view)
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		var cam := Camera3D.new()
		cam.environment = env
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = size * 2.0
		view.add_child(cam)
		cam.position = Vector3(0, 0, 500)
		cam.far = 1000.0
		var parts: Array[MeshInstance3D] = []
		for f in 8:
			var m := MeshInstance3D.new()
			m.mesh = mesh
			view.add_child(m)
			m.position = Vector3((f % 4 - 1.5) * size, (0.5 - floorf(f / 4.0)) * size - middle, 0)
			m.rotation.y = -f * TAU / 8.0   # frame f shows the side that faces angle f/8 of a turn
			parts.append(m)
		for pass_name in ["color", "normal"]:
			for m in parts:
				for s in mesh.get_surface_count():
					var from := mesh.surface_get_material(s)
					var mat := ShaderMaterial.new()
					mat.shader = Shader.new()
					var leafy := from is ShaderMaterial
					mat.shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform mat3 back;
varying vec3 n;
void vertex() { n = NORMAL; }
void fragment() {
	vec4 c = texture(tex, UV);
	%s
	vec3 d = normalize(n);
	ALBEDO = %s;
}""" % ["if (c.a < 0.42) discard;" if leafy else "", "c.rgb" if pass_name == "color" else "pow(d * 0.5 + 0.5, vec3(2.2))"]
					mat.set_shader_parameter("tex", from.get_shader_parameter("color_tex") if leafy else from.albedo_texture)
					m.set_surface_override_material(s, mat)
			for i in 6: await process_frame
			await RenderingServer.frame_post_draw
			var img := view.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.fix_alpha_edges()
			img.save_png("res://billboard_imposters/%s_%s.png" % [k.model, pass_name])
		var f := FileAccess.open("res://billboard_imposters/%s.json" % k.model, FileAccess.WRITE)
		f.store_string(JSON.stringify({"size": size, "middle": middle}))
		f.close()
		view.queue_free()
		print("imposter ", k.model, " size ", size)
	quit()
