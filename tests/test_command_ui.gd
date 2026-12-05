extends TestCase


func _w() -> World:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))  # id 1
	w.spawn_unit(0, "scavenger", Vector2i(6, 2))  # id 2
	w.spawn_unit(0, "militia", Vector2i(7, 2))  # id 3
	w.spawn_unit(1, "militia", Vector2i(20, 20))  # id 4
	w.spawn_building(0, "shelter", Vector2i(10, 1), false)  # id 5
	w.step([])
	return w


func test_builder_card_has_build_buttons_with_hotkeys() -> void:
	var b := CommandCard.buttons_for(_w(), 0, [2])
	assert_eq(b[0], {"action": "build", "type": "shelter", "hotkey": "Q", "enabled": true})
	assert_eq(b.filter(func(x): return x.type == "hub")[0].enabled, false)


func test_hub_card_trains_scavenger_and_cancel_when_queued() -> void:
	var w := _w()
	# Plan 3: the hub also lists its researches after the train button.
	assert_eq(CommandCard.buttons_for(w, 0, [1]).map(func(x): return x.action), ["train", "research", "research", "research"])
	w.step([Commands.train(0, 1, "scavenger")])
	assert_eq(CommandCard.buttons_for(w, 0, [1]).map(func(x): return x.hotkey), ["Q", "W", "E", "R", "X"])


func test_right_click_enemy_is_attack_and_unfinished_is_assist() -> void:
	var w := _w()
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3], 4, Vector2i(20, 20))[0].type, "attack")
	assert_eq(OrderLogic.order_for_right_click(w, 0, [2], 5, Vector2i(10, 1))[0].type, "assist")
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3], 5, Vector2i(10, 1))[0].type, "move")


func test_right_click_ground_with_building_is_rally() -> void:
	assert_eq(OrderLogic.order_for_right_click(_w(), 0, [1], -1, Vector2i(9, 9))[0].type, "rally")


func test_control_groups_drop_dead() -> void:
	var w := _w()
	var g := ControlGroups.new()
	g.assign(1, [2, 3])
	w.remove_entity(3)
	assert_eq(g.recall(1, w), [2])


# --- additional coverage (controller rulings) ---


func test_build_button_order_and_hotkeys() -> void:
	var b := CommandCard.buttons_for(_w(), 0, [2])
	assert_eq(b.map(func(x): return x.type), ["shelter", "farm", "scrapyard", "fuel_depot", "barracks", "watchtower", "wall", "hub", "workshop"])
	assert_eq(b.map(func(x): return x.hotkey), ["Q", "W", "E", "R", "A", "S", "D", "F", "Z"])


func test_card_empty_for_military_mixed_enemy_and_foundation() -> void:
	var w := _w()
	assert_eq(CommandCard.buttons_for(w, 0, [3]), [])
	assert_eq(CommandCard.buttons_for(w, 0, [1, 2]), [], "building + unit is mixed")
	assert_eq(CommandCard.buttons_for(w, 0, []), [])
	assert_eq(CommandCard.buttons_for(w, 0, [5]), [], "foundation trains nothing")
	assert_eq(CommandCard.buttons_for(w, 1, [1]), [], "not own")
	assert_eq(CommandCard.buttons_for(w, 0, [4]), [], "enemy unit")


func test_train_button_disabled_when_unaffordable_or_queue_full() -> void:
	var w := _w()
	w.stock[0]["food"] = 1000
	for i in Defs.QUEUE_MAX:
		w.step([Commands.train(0, 1, "scavenger")])
	var b := CommandCard.buttons_for(w, 0, [1])
	assert_eq(b[0], {"action": "train", "type": "scavenger", "hotkey": "Q", "enabled": false})
	assert_eq(CommandCard.button_for_key(b, "X").action, "cancel")
	assert_eq(CommandCard.button_for_key(b, "X").enabled, true)
	var w2 := _w()
	w2.stock[0]["food"] = 10
	assert_eq(CommandCard.buttons_for(w2, 0, [1])[0].enabled, false)


func test_barracks_card_trains_in_order() -> void:
	var w := _w()
	var b := w.spawn_building(0, "barracks", Vector2i(14, 10))
	var hk := CommandCard.buttons_for(w, 0, [b.id]).map(func(x): return [x.type, x.hotkey])
	assert_eq(hk, [["militia", "Q"], ["crossbow", "W"]])


func test_right_click_resource_farm_and_military_on_resource() -> void:
	var w := _w()
	var r := w.spawn_resource("scrap_heap", Vector2i(30, 30))
	var farm := w.spawn_building(0, "farm", Vector2i(14, 14))
	assert_eq(OrderLogic.order_for_right_click(w, 0, [2], r.id, Vector2i(30, 30))[0].type, "gather")
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3], r.id, Vector2i(30, 30))[0].type, "move")
	assert_eq(OrderLogic.order_for_right_click(w, 0, [2], farm.id, Vector2i(14, 14))[0].type, "gather")
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3], farm.id, Vector2i(14, 14))[0].type, "move")
	assert_eq(OrderLogic.order_for_right_click(w, 0, [2], 1, Vector2i(2, 2))[0].type, "move", "own complete hub")
	var c: Dictionary = OrderLogic.order_for_right_click(w, 0, [2, 3], 4, Vector2i(20, 20))[0]
	assert_eq([c.type, c.target], ["attack", 4])


func test_rally_only_for_training_building() -> void:
	var w := _w()
	var c: Dictionary = OrderLogic.order_for_right_click(w, 0, [1], -1, Vector2i(9, 9))[0]
	assert_eq([c.building, c.tile], [1, Vector2i(9, 9)])
	var tower := w.spawn_building(0, "watchtower", Vector2i(14, 14))
	assert_eq(OrderLogic.order_for_right_click(w, 0, [tower.id], -1, Vector2i(9, 9)), [])


func test_right_click_target_ignores_hidden_enemy() -> void:
	var w := _w()
	var g := Vector2(20.5, 20.5)
	assert_eq(OrderLogic.right_click_target(w, g), 4, "no viewer: unfiltered")
	assert_eq(OrderLogic.right_click_target(w, g, 0), -1, "enemy militia is in fog for player 0")
	assert_eq(OrderLogic.right_click_target(w, g, 1), 4)


func test_left_click_pick_selects_own_building_or_unit() -> void:
	var w := _w()
	assert_eq(OrderLogic.left_click_pick(w, 0, Vector2(2.5, 2.5)), 1)
	assert_eq(OrderLogic.left_click_pick(w, 0, Vector2(6.5, 2.5)), 2)
	assert_eq(OrderLogic.left_click_pick(w, 1, Vector2(2.5, 2.5)), -1)
	assert_eq(OrderLogic.left_click_pick(w, 0, Vector2(20.5, 20.5)), -1)


func test_selection_rules_unit_and_building_exclusive() -> void:
	var w := _w()
	assert_eq(OrderLogic.merge_selection(w, [2], [3], true), [2, 3])
	assert_eq(OrderLogic.merge_selection(w, [2, 3], [1], true), [1], "building replaces units")
	assert_eq(OrderLogic.merge_selection(w, [1], [2], true), [2], "units replace building")
	assert_eq(OrderLogic.merge_selection(w, [2], [3], false), [3])


func test_control_groups_assign_copies_and_unknown_group_is_empty() -> void:
	var w := _w()
	var g := ControlGroups.new()
	var sel := [2, 3]
	g.assign(4, sel)
	sel.append(1)
	assert_eq(g.recall(4, w), [2, 3])
	assert_eq(g.recall(5, w), [])
	g.assign(4, [1])
	assert_eq(g.recall(4, w), [1])


func test_ctrl_assign_with_empty_selection_keeps_group() -> void:
	var w := _w()
	var g := ControlGroups.new()
	g.assign(2, [2, 3])
	g.assign(2, [])
	assert_eq(g.recall(2, w), [2, 3])


func test_recalling_empty_or_dead_group_keeps_selection() -> void:
	var w := _w()
	var g := ControlGroups.new()
	g.assign(1, [3])
	assert_eq(g.selection_after_recall(1, w, [2]), [3])
	w.remove_entity(3)
	assert_eq(g.selection_after_recall(1, w, [2]), [2], "fully dead group is a no-op")
	assert_eq(g.selection_after_recall(7, w, [2]), [2], "never-assigned group is a no-op")


func test_placement_top_left_centres_footprint() -> void:
	assert_eq(Placement.top_left_for(Vector2i(10, 10), 3), Vector2i(9, 9))
	assert_eq(Placement.top_left_for(Vector2i(10, 10), 2), Vector2i(10, 10))
	assert_eq(Placement.top_left_for(Vector2i(10, 10), 1), Vector2i(10, 10))


func test_placement_valid_requires_place_and_afford() -> void:
	var w := _w()
	assert_true(Placement.is_valid(w, 0, "barracks", Vector2i(3, 6)))
	assert_false(Placement.is_valid(w, 0, "barracks", Vector2i(30, 30)), "unexplored")
	assert_false(Placement.is_valid(w, 0, "hub", Vector2i(3, 6)), "unaffordable")


func test_has_own_military_gates_attack_move_key() -> void:
	var w := World.new(GameMap.new(40), 2)
	var sc := w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	var mi := w.spawn_unit(0, "militia", Vector2i(6, 5))
	var en := w.spawn_unit(1, "militia", Vector2i(9, 9))
	assert_false(OrderLogic.has_own_military(w, 0, []))
	assert_false(OrderLogic.has_own_military(w, 0, [sc.id]))
	assert_false(OrderLogic.has_own_military(w, 0, [en.id]))
	assert_true(OrderLogic.has_own_military(w, 0, [sc.id, mi.id]))
