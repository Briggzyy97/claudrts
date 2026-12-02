extends TestCase


func _wall_map() -> GameMap:
	var m := GameMap.new(10)
	for y in range(0, 9):
		m.set_terrain(Vector2i(5, y), GameMap.RUIN)  # wall with gap at y=9
	return m


func test_straight_path() -> void:
	var p := Pathfinder.find_path(GameMap.new(10), Vector2i(0, 0), Vector2i(3, 0))
	assert_eq(p, [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)] as Array[Vector2i])


func test_routes_around_wall() -> void:
	var p := Pathfinder.find_path(_wall_map(), Vector2i(2, 2), Vector2i(8, 2))
	assert_true(p.size() > 0)
	assert_eq(p[-1], Vector2i(8, 2))
	assert_true(Vector2i(5, 9) in p)


func test_no_corner_cutting() -> void:
	var m := GameMap.new(4)
	m.set_terrain(Vector2i(1, 0), GameMap.RUIN)
	m.set_terrain(Vector2i(0, 1), GameMap.RUIN)
	assert_eq(Pathfinder.find_path(m, Vector2i(0, 0), Vector2i(1, 1)), [] as Array[Vector2i])


func test_blocked_goal_uses_nearest_passable() -> void:
	var m := GameMap.new(10)
	m.set_terrain(Vector2i(6, 6), GameMap.WATER)
	var p := Pathfinder.find_path(m, Vector2i(0, 6), Vector2i(6, 6))
	assert_eq(p[-1], Vector2i(6, 5))  # ring-1 tie broken by lower y


func test_unreachable_returns_empty() -> void:
	var m := GameMap.new(6)
	for y in 6:
		m.set_terrain(Vector2i(3, y), GameMap.WATER)
	assert_eq(Pathfinder.find_path(m, Vector2i(0, 0), Vector2i(5, 5)), [] as Array[Vector2i])


func test_deterministic() -> void:
	var m: GameMap = MapGenerator.generate(4).map
	var t0 := Time.get_ticks_usec()
	var a := Pathfinder.find_path(m, Vector2i(16, 16), Vector2i(111, 111))
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("pathfinder 16,16 -> 111,111: %d steps in %.1f ms" % [a.size(), ms])
	assert_eq(a, Pathfinder.find_path(m, Vector2i(16, 16), Vector2i(111, 111)))


func test_approach_tile_for_3x3() -> void:
	var t := Pathfinder.approach_tile(GameMap.new(20), Vector2i(10, 10), Vector2i(0, 11), 3)
	assert_eq(t, Vector2i(9, 11))
