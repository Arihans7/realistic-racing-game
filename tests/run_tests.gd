extends SceneTree
## Headless tests. Run: godot --headless --fixed-fps 120 --path . -s tests/run_tests.gd -- <suite> [args]

var failures := 0
var passed := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
		print("  ok    ", what)
	else:
		failures += 1
		print("  FAIL  ", what)

func near(value: float, target: float, tolerance: float, what: String) -> void:
	check(absf(value - target) <= absf(target) * tolerance, "%s: %.3f (target %.3f +-%d%%)" % [what, value, target, roundi(tolerance * 100)])

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var suite: String = args[0] if args.size() > 0 else "tire"
	var script: Script = load("res://tests/test_%s.gd" % suite)
	if script == null or not script.can_instantiate():
		print("FAIL  suite '%s' did not load" % suite)
		quit(1)
		return
	print("suite ", suite, " ", args.slice(1))
	await script.new().run(self, args.slice(1))
	print("RESULT %s %s: %d passed, %d failed" % [suite, " ".join(args.slice(1)), passed, failures])
	quit(1 if failures > 0 or passed == 0 else 0)
