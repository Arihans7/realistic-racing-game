extends SceneTree
## Drives one car in real time and saves what the mixer plays. godot --headless --path . -s tests/record.gd -- <car> <out.wav>
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 3: await process_frame
	var tape := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, tape)
	game.start(StringName(args[0]))
	game.controls.set_physics_process(false)
	tape.set_recording_active(true)
	for step in [[1.5, 0.0, 0.0, 0.0], [7.0, 1.0, 0.0, 0.0], [1.5, 0.0, 0.0, 0.0], [1.5, 0.6, 0.0, 1.0], [2.0, 0.0, 1.0, 0.0]]:
		for i in int(step[0] * 120):
			game.controls.apply(1.0 / 120.0, step[1], step[2], step[3], 0.0, 0.0)
			await physics_frame
	tape.set_recording_active(false)
	tape.get_recording().save_to_wav(args[1])
	print("RECORDED ", args[0], " top ", roundi(game.car.speed_mps * 3.6))
	quit()
