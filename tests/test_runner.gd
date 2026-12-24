extends Node
## Headless test runner:
##   godot --headless --path . res://tests/test_runner.tscn
## Discovers *_test.gd under tests/unit and tests/integration, runs every
## test_* method and exits with code 1 if anything failed.

const TEST_DIRS: PackedStringArray = ["res://tests/unit", "res://tests/integration"]


func _ready() -> void:
	# Let autoloads finish _ready before tests touch them.
	await get_tree().process_frame
	var passed := 0
	var failed := 0
	for dir_path in TEST_DIRS:
		var files := DirAccess.get_files_at(dir_path)
		files.sort()
		for file_name in files:
			if not file_name.ends_with("_test.gd"):
				continue
			var script: GDScript = load(dir_path.path_join(file_name))
			if script == null or not script.can_instantiate():
				print("FAIL  %s: could not load" % file_name)
				failed += 1
				continue
			for method in script.get_script_method_list():
				var name: String = method["name"]
				if not name.begins_with("test_"):
					continue
				var test: TestCase = script.new()
				test.before_each()
				await test.call(name)
				test.after_each()
				if test.failures.is_empty():
					passed += 1
				else:
					failed += 1
					print("FAIL  %s::%s" % [file_name, name])
					for f in test.failures:
						print("        - " + f)
	print("\n%d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)
