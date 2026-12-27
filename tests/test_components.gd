extends RefCounted
## Component switches and graphics presets.
func run(t, _args) -> void:
	var got := []
	Components.clear()
	Components.register(&"test_effect", func(on: bool): got.append(on))
	t.check(Components.ids() == [&"test_effect"], "a registered component is listed")
	got.clear()
	Components.set_on(&"test_effect", false)
	Components.set_on(&"test_effect", true)
	t.check(got == [false, true], "switching off and on reaches the component")
	t.check(Components.set_on(&"nonsense", false) == false and got.size() == 2, "an unknown name is refused and changes nothing")
	Components.set_on(&"test_effect", false)
	t.check(not Components.is_on(&"test_effect"), "it remembers being off")
	Components.clear()
	got.clear()
	Components.register(&"test_effect", func(on: bool): got.append(on))
	t.check(not Components.is_on(&"test_effect") and got == [false], "off stays off on the next map, and the component is told")
	# design section 4: every component is a file or folder of its own; planar reflection comes with the City
	var missing := []
	for id in ["ambient_occlusion", "hdri_sky", "soft_shadows", "subsurface_scattering", "particles", "volumetric_light", "motion_blur", "color_grade", "frustum_culling", "occlusion_culling", "draw_call_batching", "billboard_imposters", "light_baking", "object_pooling", "audio_synthesis", "procedural_generation", "pbr_material", "wave_shader", "atmospheric_scattering", "volumetric_clouds"]:
		if DirAccess.get_files_at("res://" + id).is_empty(): missing.append(id)
	t.check(missing.is_empty(), "every component has its own folder (missing: %s)" % ", ".join(missing))
	var env := Environment.new()
	var view := SubViewport.new()
	t.root.add_child(view)
	view.use_taa = true
	GraphicsPreset.apply(&"high", view, env)
	t.check(view.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2, "High upscales with FSR 2")
	t.near(view.scaling_3d_scale, 0.67, 0.001, "High render scale")
	t.check(not view.use_taa, "High leaves smoothing to FSR 2")
	t.check(not env.ssao_enabled, "Godot's own ambient occlusion stays off; ours replaces it")
	GraphicsPreset.apply(&"ultra", view, env)
	t.near(view.scaling_3d_scale, 1.0, 0.001, "Ultra renders at full size")
	view.queue_free()
	Components.clear()
