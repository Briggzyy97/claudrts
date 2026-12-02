extends SceneTree
## Headless test runner.
## Usage: godot --headless --path . -s tests/run_tests.gd [-- --filter=<substring>]


func _init() -> void:
	var filter := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--filter="):
			filter = arg.substr("--filter=".length())

	var files: Array[String] = []
	var dir := DirAccess.open("res://tests")
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			files.append(f)
	files.sort()

	var passed := 0
	var failed := 0
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		var names: Array[String] = []
		for m in script.get_script_method_list():
			if String(m["name"]).begins_with("test_"):
				names.append(m["name"])
		names.sort()
		for n in names:
			var label := "%s::%s" % [f, n]
			if filter != "" and not label.contains(filter):
				continue
			var inst = script.new()
			inst.call(n)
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
