extends TestCase


func test_tile_center() -> void:
	assert_eq(Fx.tile_center(Vector2i(3, 4)), Vector2i(3500, 4500))


func test_to_tile() -> void:
	assert_eq(Fx.to_tile(Vector2i(3999, 4000)), Vector2i(3, 4))


func test_isqrt() -> void:
	assert_eq(Fx.isqrt(0), 0)
	assert_eq(Fx.isqrt(15), 3)
	assert_eq(Fx.isqrt(16), 4)
	assert_eq(Fx.isqrt(2_000_000_000_000), 1414213)


func test_dist() -> void:
	assert_eq(Fx.dist(Vector2i(0, 0), Vector2i(3000, 4000)), 5000)


func test_step_toward_partial() -> void:
	assert_eq(Fx.step_toward(Vector2i(0, 0), Vector2i(3000, 4000), 500), Vector2i(300, 400))


func test_step_toward_arrives() -> void:
	assert_eq(Fx.step_toward(Vector2i(0, 0), Vector2i(30, 40), 500), Vector2i(30, 40))


## sim/ must stay integer-only and engine-free (determinism). Scans every sim script with
## comments stripped.
func test_sim_sources_have_no_floats_or_engine_calls() -> void:
	var re := RegEx.new()
	re.compile("\\bfloat\\b|\\b\\d+\\.\\d+|\\b\\d+\\.(?!\\w)|\\bceili?\\b|\\bfloori?\\b|\\broundi?\\b|\\brandf|\\brandi\\b|\\bOS\\.|\\bTime\\.|\\bEngine\\.|\\bstatic var\\b|\\bSceneTree\\b")
	var bad: Array[String] = []
	var stack: Array[String] = ["res://sim"]
	while not stack.is_empty():
		var path: String = stack.pop_back()
		var d := DirAccess.open(path)
		for sub in d.get_directories():
			stack.append(path + "/" + sub)
		for f in d.get_files():
			if not f.ends_with(".gd"):
				continue
			var lines := FileAccess.get_file_as_string(path + "/" + f).split("\n")
			for i in lines.size():
				var code := lines[i]
				var hash_at := code.find("#")
				if hash_at >= 0:
					code = code.substr(0, hash_at)
				if re.search(code) != null:
					bad.append("%s/%s:%d %s" % [path, f, i + 1, code.strip_edges()])
	assert_eq(bad, [] as Array[String])


func test_spatial_grid_cells_round_up() -> void:
	var w := World.new(GameMap.new(41), 1)
	w.grid.rebuild(w)
	assert_eq(w.grid._cells, 11)
