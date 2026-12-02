extends TestCase


func test_unit_reveals_disc_of_sight() -> void:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_unit(0, "scavenger", Vector2i(20, 20))
	w.step([])
	assert_true(w.is_visible(0, Vector2i(26, 20)))
	assert_false(w.is_visible(0, Vector2i(27, 20)))
	assert_true(w.is_visible(0, Vector2i(24, 24)))
	assert_false(w.is_visible(0, Vector2i(25, 25)))
	assert_false(w.is_visible(1, Vector2i(20, 20)))


func test_explored_is_sticky() -> void:
	var w := World.new(GameMap.new(40), 1)
	var u := w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	w.step([])
	w.step([Commands.move(0, [u.id], Vector2i(35, 35))])
	for i in 800:
		w.step([])
	assert_false(w.is_visible(0, Vector2i(5, 5)))
	assert_true(w.is_explored(0, Vector2i(5, 5)))


func test_recomputed_on_interval_only() -> void:
	var w := World.new(GameMap.new(40), 1)
	w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	w.step([])
	var v := w.vis_version
	w.step([])
	w.step([])
	w.step([])
	assert_eq(w.vis_version, v)
	w.step([])
	assert_eq(w.vis_version, v + 1)


func test_cannot_place_in_unexplored() -> void:
	var w := World.new(GameMap.new(60), 1)
	w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	w.step([])
	assert_true(w.can_place(0, "shelter", Vector2i(7, 5)))
	assert_false(w.can_place(0, "shelter", Vector2i(50, 50)))


func test_bounds_and_invalid_players() -> void:
	var w := World.new(GameMap.new(20), 1)
	w.spawn_unit(0, "scavenger", Vector2i(1, 1))
	w.step([])
	assert_false(w.is_visible(0, Vector2i(-1, 0)))
	assert_false(w.is_visible(0, Vector2i(20, 0)))
	assert_false(w.is_visible(5, Vector2i(1, 1)))
	assert_false(w.is_explored(-1, Vector2i(1, 1)))
	assert_true(w.is_visible(0, Vector2i(0, 0)))  # disc clipped to the map


func test_foundation_radius_2_and_complete_uses_def_sight() -> void:
	var w := World.new(GameMap.new(40), 1)
	w.spawn_building(0, "barracks", Vector2i(10, 10), false)  # centre tile (11, 11)
	w.spawn_building(0, "barracks", Vector2i(30, 30), true)   # centre tile (31, 31), sight 5
	w.step([])
	assert_true(w.is_visible(0, Vector2i(13, 11)))
	assert_false(w.is_visible(0, Vector2i(14, 11)))
	assert_true(w.is_visible(0, Vector2i(36, 31)))
	assert_false(w.is_visible(0, Vector2i(37, 31)))


func test_recompute_cost_300_units() -> void:
	var w := World.new(GameMap.new(128), 2)
	for i in 300:
		w.spawn_unit(i % 2, "crossbow", Vector2i(4 + (i * 7) % 120, 4 + (i * 13) % 120))
	var t0 := Time.get_ticks_usec()
	for i in 10:
		Visibility.update(w)
	var per := (Time.get_ticks_usec() - t0) / 10
	print("visibility recompute, 300 units: %d us" % per)
	assert_true(per < 20000)
