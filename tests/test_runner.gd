extends Node
## Headless test runner:
##   godot --headless --path . res://tests/test_runner.tscn
## Discovers *_test.gd under tests/unit and tests/integration, runs every
## test_* method and exits with code 1 if anything failed. Words after "--"
## run only the files whose name contains one of them:
##   ... res://tests/test_runner.tscn -- save balance



## A script error aborts the test function without failing a check, so errors
## are collected from the engine log and fail the test they happened in.
class ScriptErrors extends Logger:
	var messages: PackedStringArray = PackedStringArray()

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			messages.append("script error: %s (%s:%d)" % [rationale if not rationale.is_empty() else code, file, line])


const TEST_DIRS: PackedStringArray = ["res://tests/unit", "res://tests/integration"]


func _ready() -> void:
	# Let autoloads finish _ready before tests touch them.
	await get_tree().process_frame
	var errors := ScriptErrors.new()
	OS.add_logger(errors)
	var passed := 0
	var failed := 0
	for dir_path in TEST_DIRS:
		var files := DirAccess.get_files_at(dir_path)
		files.sort()
		for file_name in files:
			if not file_name.ends_with("_test.gd"):
				continue
			if not _selected(file_name):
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
				errors.messages.clear()
				test.before_each()
				await test.call(name)
				test.after_each()
				test.failures.append_array(errors.messages)
				if test.failures.is_empty():
					passed += 1
				else:
					failed += 1
					print("FAIL  %s::%s" % [file_name, name])
					for f in test.failures:
						print("        - " + f)
	OS.remove_logger(errors)
	print("\n%d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func _selected(file_name: String) -> bool:
	var words := OS.get_cmdline_user_args()
	if words.is_empty():
		return true
	for w in words:
		if file_name.contains(w):
			return true
	return false
