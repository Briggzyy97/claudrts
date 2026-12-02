extends TestCase


func test_new_map_open_and_passable() -> void:
	var m := GameMap.new(8)
	assert_true(m.is_passable(Vector2i(0, 0)))
	assert_false(m.in_bounds(Vector2i(8, 0)))


func test_water_and_ruin_block() -> void:
	var m := GameMap.new(8)
	m.set_terrain(Vector2i(1, 1), GameMap.WATER)
	m.set_terrain(Vector2i(2, 2), GameMap.RUIN)
	m.set_terrain(Vector2i(3, 3), GameMap.RUBBLE)
	assert_false(m.is_passable(Vector2i(1, 1)))
	assert_false(m.is_passable(Vector2i(2, 2)))
	assert_true(m.is_passable(Vector2i(3, 3)))


func test_blocked_tile_not_passable() -> void:
	var m := GameMap.new(8)
	m.set_blocked(Vector2i(4, 4), true)
	assert_false(m.is_passable(Vector2i(4, 4)))
