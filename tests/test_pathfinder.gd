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


## Changed in the final-review fix wave: a goal on the far side of a full water wall no
## longer yields []; the path ends at the nearest tile reachable on the unit's side.
func test_unreachable_goal_ends_at_nearest_reachable_tile() -> void:
	var m := GameMap.new(6)
	for y in 6:
		m.set_terrain(Vector2i(3, y), GameMap.WATER)
	var p := Pathfinder.find_path(m, Vector2i(0, 0), Vector2i(5, 5))
	assert_true(p.size() > 0)
	assert_eq(p[-1], Vector2i(2, 5))


## [] only when nothing other than `from` is reachable.
func test_unreachable_returns_empty() -> void:
	var m := GameMap.new(6)
	for t in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		m.set_terrain(t, GameMap.WATER)
	assert_eq(Pathfinder.find_path(m, Vector2i(0, 0), Vector2i(5, 5)), [] as Array[Vector2i])


func _pocket_map() -> GameMap:
	# 20x20; a one-tile pocket at (10,10) walled by a ring of ruins.
	var m := GameMap.new(20)
	for y in range(9, 12):
		for x in range(9, 12):
			if x != 10 or y != 10:
				m.set_terrain(Vector2i(x, y), GameMap.RUIN)
	return m


func test_goal_in_enclosed_pocket_ends_at_nearest_reachable_tile() -> void:
	var p := Pathfinder.find_path(_pocket_map(), Vector2i(0, 10), Vector2i(10, 10))
	assert_true(p.size() > 0)
	assert_eq(p[-1], Vector2i(10, 8))  # ring-2 tie (d2 = 4) broken by lower y


func test_nearest_passable_is_truly_nearest() -> void:
	# Everything within Chebyshev 3 of (10,10) is water except the corner (13,13), d2 = 18.
	# The ring-4 tile (10,6) has d2 = 16 and must win.
	var m := GameMap.new(30)
	for y in range(7, 14):
		for x in range(7, 14):
			m.set_terrain(Vector2i(x, y), GameMap.WATER)
	m.set_terrain(Vector2i(13, 13), GameMap.OPEN)
	assert_eq(Pathfinder.nearest_passable(m, Vector2i(10, 10)), Vector2i(10, 6))
	var p := Pathfinder.find_path(m, Vector2i(0, 0), Vector2i(10, 10))
	assert_eq(p[-1], Vector2i(10, 6))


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


func test_pocket_goal_on_generated_map_is_bounded() -> void:
	# Seed 3 has an enclosed pocket at (73,0) (not reachable from player 0's start).
	var g := MapGenerator.generate(3)
	var m: GameMap = g.map
	var s: Vector2i = g.starts[0]
	assert_false(MapGenerator.starts_connected(m, s, Vector2i(73, 0)), "precondition: (73,0) is a pocket")
	var t0 := Time.get_ticks_usec()
	var r := Pathfinder.search(m, s, Vector2i(73, 0))
	print("pocket goal seed 3: %d expansions in %.1f ms" % [r.expansions, (Time.get_ticks_usec() - t0) / 1000.0])
	var p: Array[Vector2i] = r.path
	assert_true(p.size() > 0)
	assert_true(MapGenerator.starts_connected(m, s, p[-1]), "path ends in the start's region")
	assert_true(r.expansions < 4000, "expansions %d" % r.expansions)


func test_approach_tile_prefers_reachable_ring_tile() -> void:
	# (9,10) is the ring tile nearest `from` but sits in a sealed pocket; (10,9) is reachable.
	var m := GameMap.new(20)
	m.set_blocked(Vector2i(10, 10), true)
	for t in [Vector2i(8, 10), Vector2i(9, 9), Vector2i(9, 11)]:
		m.set_terrain(t, GameMap.RUIN)
	assert_eq(Pathfinder.approach_tile(m, Vector2i(10, 10), Vector2i(0, 10)), Vector2i(10, 9))


func test_region_labels_update_after_changes() -> void:
	var m := GameMap.new(6)
	for y in 6:
		m.set_terrain(Vector2i(3, y), GameMap.WATER)
	assert_ne(m.region_of(Vector2i(0, 0)), m.region_of(Vector2i(5, 5)))
	assert_eq(m.region_of(Vector2i(3, 2)), -1)
	m.set_terrain(Vector2i(3, 2), GameMap.OPEN)
	assert_eq(m.region_of(Vector2i(0, 0)), m.region_of(Vector2i(5, 5)))
	m.set_blocked(Vector2i(3, 2), true)
	assert_ne(m.region_of(Vector2i(0, 0)), m.region_of(Vector2i(5, 5)))
