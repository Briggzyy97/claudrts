extends SceneTree


## Records engine errors (runtime errors, failed asserts in engine code) while a test runs.
class ErrorCatcher extends Logger:
	var errors: Array[String] = []
	var mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		mutex.lock()
		errors.append("%s:%d %s %s" % [file, line, code, rationale])
		mutex.unlock()

	func take() -> Array[String]:
		mutex.lock()
		var out := errors.duplicate()
		errors.clear()
		mutex.unlock()
		return out
## Headless test runner.
## Usage: godot --headless --path . -s tests/run_tests.gd [-- --filter=<substring>]


func _init() -> void:
	var filter := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--filter="):
			filter = arg.substr("--filter=".length())

	var files: Array[String] = []
	var catcher := ErrorCatcher.new()
	OS.add_logger(catcher)
	var dir := DirAccess.open("res://tests")
	if dir == null:
		print("FAIL cannot open res://tests")
		quit(1)
		return
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			files.append(f)
	files.sort()

	var passed := 0
	var failed := 0
	for f in files:
		catcher.take()
		var script: GDScript = load("res://tests/" + f) as GDScript
		if script == null or not script.can_instantiate():
			failed += 1
			print("FAIL ", f, " (failed to load / parse error)")
			for e in catcher.take():
				print("     ", e)
			continue
		var names: Array[String] = []
		for m in script.get_script_method_list():
			if String(m["name"]).begins_with("test_"):
				names.append(m["name"])
		names.sort()
		if names.is_empty():
			failed += 1
			print("FAIL ", f, " (no test_ methods found)")
			continue
		for n in names:
			var label := "%s::%s" % [f, n]
			if filter != "" and not label.contains(filter):
				continue
			var inst = script.new()
			catcher.take()
			inst.call(n)
			for e in catcher.take():
				inst.failures.append("engine error: " + e)
			if inst.failures.is_empty():
				passed += 1
				print("PASS ", label)
			else:
				failed += 1
				print("FAIL ", label)
				for msg in inst.failures:
					print("     ", msg)
	print("%d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
