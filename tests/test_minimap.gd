extends TestCase


func _dot_at(dots: Array, pos: Vector2) -> Dictionary:
	for d in dots:
		if (d.pos as Vector2).is_equal_approx(pos):
			return d
	return {}


func test_transform_round_trip() -> void:
	assert_eq(MinimapLogic.to_px(Vector2(64, 32), 128, 200), Vector2(100, 50))
	assert_eq(MinimapLogic.to_px(Vector2(0, 128), 128, 200), Vector2(0, 200))
	for t in [Vector2(0, 0), Vector2(12.5, 99.25), Vector2(127, 1)]:
		var back := MinimapLogic.to_tile(MinimapLogic.to_px(t, 128, 200), 128, 200)
		assert_true(back.is_equal_approx(t), "round trip %s -> %s" % [t, back])


func test_click_maps_to_ground_point() -> void:
	# Minimap pixel (100, 50) of a 200 px minimap over a 128-tile map = ground (64, 32).
	assert_eq(MinimapLogic.to_tile(Vector2(100, 50), 128, 200), Vector2(64, 32))
	assert_eq(MinimapLogic.to_tile(Vector2(25, 175), 64, 200), Vector2(8, 56))
	# Points outside the panel clamp onto the map.
	assert_eq(MinimapLogic.to_tile(Vector2(-10, 230), 128, 200), Vector2(0, 128))


func test_cell_colour_by_fog() -> void:
	var w := World.new(GameMap.new(60), 1)
	var u := w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	w.step([])
	var base := MinimapLogic.terrain_color(GameMap.OPEN)
	assert_eq(MinimapLogic.cell_color(w, 0, Vector2i(5, 5)), base)  # visible: full
	assert_eq(MinimapLogic.cell_color(w, 0, Vector2i(50, 50)), Color(0, 0, 0))  # unexplored: black
	w.step([Commands.move(0, [u.id], Vector2i(50, 5))])
	for i in 600:
		w.step([])
	assert_false(w.is_visible(0, Vector2i(5, 5)))
	var dim := MinimapLogic.cell_color(w, 0, Vector2i(5, 5))
	assert_true(dim.is_equal_approx(Color(base.r * 0.45, base.g * 0.45, base.b * 0.45)), "explored dimmed: %s" % dim)


func test_water_and_ruin_colours_differ_from_ground() -> void:
	var g := MinimapLogic.terrain_color(GameMap.OPEN)
	assert_ne(MinimapLogic.terrain_color(GameMap.WATER), g)
	assert_ne(MinimapLogic.terrain_color(GameMap.RUIN), g)


func test_own_units_in_team_colour() -> void:
	var w := World.new(GameMap.new(60), 2)
	var u := w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	w.step([])
	var d := _dot_at(MinimapLogic.dots(w, 0), Vector2(u.pos) / 1000.0)
	assert_false(d.is_empty())
	assert_eq(d.color, UiStyle.TEAM_COLORS[0])
	# Seen by player 1 (who has nothing there) the unit is not shown.
	assert_true(_dot_at(MinimapLogic.dots(w, 1), Vector2(u.pos) / 1000.0).is_empty())


func test_enemy_unit_dot_only_when_visible() -> void:
	var w := World.new(GameMap.new(60), 2)
	w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	var near := w.spawn_unit(1, "scavenger", Vector2i(8, 5))
	var far := w.spawn_unit(1, "scavenger", Vector2i(40, 40))
	w.step([])
	var dots := MinimapLogic.dots(w, 0)
	var d := _dot_at(dots, Vector2(near.pos) / 1000.0)
	assert_false(d.is_empty())
	assert_eq(d.color, UiStyle.TEAM_COLORS[1])
	assert_true(_dot_at(dots, Vector2(far.pos) / 1000.0).is_empty())


func test_enemy_building_dot_once_explored() -> void:
	var w := World.new(GameMap.new(60), 2)
	var u := w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	var seen := w.spawn_building(1, "barracks", Vector2i(9, 5))
	var other := w.spawn_building(1, "barracks", Vector2i(40, 40))
	w.step([])
	w.step([Commands.move(0, [u.id], Vector2i(50, 50))])
	for i in 900:
		w.step([])
	assert_false(w.is_visible(0, Vector2i(9, 5)))
	var dots := MinimapLogic.dots(w, 0)
	var d := _dot_at(dots, Vector2(seen.pos) / 1000.0)
	assert_false(d.is_empty(), "explored enemy building keeps its dot")
	assert_eq(d.color, UiStyle.TEAM_COLORS[1])
	# Its owner always sees its own buildings.
	assert_false(_dot_at(MinimapLogic.dots(w, 1), Vector2(other.pos) / 1000.0).is_empty())
	# A never-explored enemy building has no dot.
	var w2 := World.new(GameMap.new(60), 2)
	w2.spawn_unit(0, "scavenger", Vector2i(5, 5))
	var hidden := w2.spawn_building(1, "barracks", Vector2i(40, 40))
	w2.step([])
	assert_true(_dot_at(MinimapLogic.dots(w2, 0), Vector2(hidden.pos) / 1000.0).is_empty())


func test_neutral_enclave_gold_and_resources_small() -> void:
	var w := World.new(GameMap.new(60), 1)
	w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	var en := w.spawn_building(-1, "signal_keepers", Vector2i(8, 4))
	var res := w.spawn_resource("scrap_heap", Vector2i(4, 8))
	var far_res := w.spawn_resource("scrap_heap", Vector2i(50, 50))
	w.step([])
	var dots := MinimapLogic.dots(w, 0)
	var de := _dot_at(dots, Vector2(en.pos) / 1000.0)
	assert_false(de.is_empty())
	assert_eq(de.color, MinimapLogic.ENCLAVE_COLOR)
	var dr := _dot_at(dots, Vector2(res.pos) / 1000.0)
	assert_false(dr.is_empty())
	assert_eq(dr.color, MinimapLogic.RESOURCE_COLOR)
	assert_true(int(dr.size) < int(de.size))
	assert_true(_dot_at(dots, Vector2(far_res.pos) / 1000.0).is_empty())


func test_camera_quad_closes_ground_points() -> void:
	var q := MinimapLogic.camera_quad([Vector3(10, 0, 5), Vector3(30, 0, 5), Vector3(26, 0, 20), Vector3(14, 0, 20)])
	assert_eq(q.size(), 5)
	assert_eq(q[0], Vector2(10, 5))
	assert_eq(q[2], Vector2(26, 20))
	assert_eq(q[4], q[0])
	# A missed corner (null ray hit) gives no quad.
	assert_eq(MinimapLogic.camera_quad([Vector3(1, 0, 1), null, Vector3(2, 0, 2), Vector3(3, 0, 3)]).size(), 0)
