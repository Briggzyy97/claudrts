extends TestCase


func test_pay_all_or_nothing() -> void:
	var w := World.new(GameMap.new(20), 1)
	assert_false(Economy.pay(w, 0, {"scrap": 150, "fuel": 500}))
	assert_eq(w.stock[0].scrap, 200)
	assert_true(Economy.pay(w, 0, {"scrap": 150, "fuel": 50}))
	assert_eq(w.stock[0].scrap, 50)
	assert_eq(w.stock[0].fuel, 50)


func test_pay_unknown_resource_unaffordable() -> void:
	var w := World.new(GameMap.new(20), 1)
	assert_false(Economy.can_afford(w, 0, {"gold": 1}))
	assert_false(Economy.pay(w, 0, {"scrap": 10, "gold": 1}))
	assert_eq(w.stock[0].scrap, 200)
	assert_false(w.stock[0].has("gold"))


func test_refund() -> void:
	var w := World.new(GameMap.new(20), 1)
	Economy.refund(w, 0, {"scrap": 25, "fuel": 5})
	assert_eq(w.stock[0].scrap, 225)
	assert_eq(w.stock[0].fuel, 105)


func test_pop_cap_counts_complete_only_and_caps_200() -> void:
	var w := World.new(GameMap.new(128), 1)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	w.spawn_building(0, "shelter", Vector2i(10, 1), false)
	assert_eq(Economy.pop_cap(w, 0), 5)
	for i in 50:
		w.spawn_building(0, "shelter", Vector2i(2 * (i % 25), 20 + 2 * (i / 25)))
	assert_eq(Economy.pop_cap(w, 0), 200)


func test_pop_used_counts_units_not_queued() -> void:
	var w := World.new(GameMap.new(20), 2)
	w.spawn_unit(0, "scavenger", Vector2i(1, 1))
	w.spawn_unit(0, "militia", Vector2i(2, 1))
	w.spawn_unit(1, "militia", Vector2i(3, 1))
	var b := w.spawn_building(0, "barracks", Vector2i(10, 10))
	b.queue = ["militia", "crossbow"]
	assert_eq(Economy.pop_used(w, 0), 2)
	assert_eq(Economy.pop_used(w, 1), 1)


func test_can_place_rules() -> void:
	var w := World.new(GameMap.new(20), 2)
	w.map.set_terrain(Vector2i(5, 5), GameMap.WATER)
	w.explored[0].fill(1)  # setup: fog starts unexplored
	w.spawn_unit(1, "militia", Vector2i(10, 10))
	assert_true(w.can_place(0, "shelter", Vector2i(1, 1)))
	assert_false(w.can_place(0, "shelter", Vector2i(4, 4)))
	assert_false(w.can_place(0, "shelter", Vector2i(9, 9)))
	assert_false(w.can_place(0, "barracks", Vector2i(18, 18)))
	w.spawn_building(0, "wall", Vector2i(2, 2))
	assert_false(w.can_place(0, "shelter", Vector2i(1, 1)))


func test_can_place_unknown_type_and_unexplored() -> void:
	var w := World.new(GameMap.new(20), 2)
	w.explored[0].fill(1)  # setup: fog starts unexplored
	w.explored[1].fill(1)
	assert_false(w.can_place(0, "nonsense", Vector2i(1, 1)))
	assert_true(w.is_explored(0, Vector2i(3, 3)))
	w.explored[0][3 * 20 + 3] = 0
	assert_false(w.can_place(0, "shelter", Vector2i(2, 2)))
	assert_true(w.can_place(1, "shelter", Vector2i(2, 2)))


func test_owned_building_filters() -> void:
	var w := World.new(GameMap.new(20), 2)
	var b := w.spawn_building(1, "barracks", Vector2i(1, 1))
	var u := w.spawn_unit(1, "militia", Vector2i(10, 10))
	assert_eq(w.owned_building(0, b.id), null)
	assert_eq(w.owned_building(1, b.id), b)
	assert_eq(w.owned_building(1, "x"), null)
	assert_eq(w.owned_building(1, 999), null)
	assert_eq(w.owned_building(1, u.id), null)


func test_negative_nonint_and_bad_player_unaffordable() -> void:
	var w := World.new(GameMap.new(20), 1)
	assert_false(Economy.can_afford(w, 0, {"scrap": -5}))
	assert_false(Economy.pay(w, 0, {"scrap": -5}))
	assert_false(Economy.can_afford(w, 0, {"scrap": 1.5}))
	assert_false(Economy.can_afford(w, 0, {"scrap": "1"}))
	assert_false(Economy.can_afford(w, 3, {"scrap": 1}))
	assert_false(Economy.pay(w, -1, {"scrap": 1}))
	assert_eq(w.stock[0].scrap, 200)
