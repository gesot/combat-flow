extends Node
# Runs every method starting with "test_" in the scripts below. They mirror the
# C# edition's tests, so both editions behave the same.
# Exit code is the number of failed tests. Optional name filter after "--".

const Context := preload("test_context.gd")
const SUITES: Array[Script] = [
	preload("combo_tests.gd"),
	preload("demo_tests.gd"),
	preload("health_tests.gd"),
	preload("hitbox_tests.gd"),
	preload("reaction_tests.gd"),
]


func _ready() -> void:
	var filter := OS.get_cmdline_user_args()
	var passed := 0
	var failed := 0
	await get_tree().process_frame
	for suite in SUITES:
		var tests: RefCounted = suite.new()
		for method in suite.get_script_method_list():
			var test: String = method.name
			var title := "%s.%s" % [suite.resource_path.get_file().get_basename(), test]
			if not test.begins_with("test_"):
				continue
			if filter and not Array(filter).any(func(part: String) -> bool: return part in title):
				continue

			var context := Context.new(get_tree())
			add_child(context.world)
			await tests.call(test, context)

			get_tree().paused = false
			CombatHitstop.enabled = true
			CombatHitstop.stop()
			Engine.time_scale = 1.0
			context.world.queue_free()
			await get_tree().physics_frame
			await get_tree().process_frame

			if context.failures.is_empty():
				passed += 1
			else:
				failed += 1
			print("%s %s" % ["PASS" if context.failures.is_empty() else "FAIL", title])
			for failure in context.failures:
				print("     ", failure)

	print("\n%d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if passed == 0 else mini(failed, 100))
