extends TestCase
## Multi-building selection, Shift+N group add, double-tap centring helpers.


# ids: 1 hub, 2 barracks A, 3 barracks B, 4 shelter, 5 scavenger, 6 militia, 7 enemy barracks
func _w() -> World:
	var w := World.new(GameMap.new(60), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	w.spawn_building(0, "barracks", Vector2i(10, 1))
	w.spawn_building(0, "barracks", Vector2i(20, 1))
	w.spawn_building(0, "shelter", Vector2i(30, 1))
	w.spawn_unit(0, "scavenger", Vector2i(6, 6))
	w.spawn_unit(0, "militia", Vector2i(8, 6))
	w.spawn_building(1, "barracks", Vector2i(40, 40))
	w.stock[0] = {"food": 1000, "scrap": 1000, "fuel": 1000, "tech": 0}
	w.step([])
	return w


func _proj(v: Vector3) -> Vector2:
	return Vector2(v.x * 10.0, v.z * 10.0)


func test_shift_click_adds_same_type_building():
	var w := _w()
	assert_eq(OrderLogic.merge_selection(w, [2], [3], true), [2, 3])
	assert_eq(OrderLogic.merge_selection(w, [2], [4], true), [4], "different type replaces")
	assert_eq(OrderLogic.merge_selection(w, [2], [3], false), [3])
	assert_eq(OrderLogic.merge_selection(w, [5], [2], true), [2], "building replaces units")


func test_box_prefers_units_then_same_type_buildings():
	var w := _w()
	assert_eq(OrderLogic.box_pick(w, 0, Rect2(0, 0, 600, 600), _proj), [5, 6])
	# No units inside: buildings of the lowest-id building's type only.
	assert_eq(OrderLogic.box_pick(w, 0, Rect2(90, 0, 300, 50), _proj), [2, 3])
	assert_eq(OrderLogic.box_pick(w, 0, Rect2(290, 0, 50, 50), _proj), [4])
	assert_eq(OrderLogic.box_pick(w, 0, Rect2(390, 390, 50, 50), _proj), [], "enemy buildings never")


func test_same_type_on_screen():
	var w := _w()
	assert_eq(OrderLogic.same_type_in_rect(w, 0, 2, Rect2(0, 0, 600, 600), _proj), [2, 3])
	assert_eq(OrderLogic.same_type_in_rect(w, 0, 2, Rect2(90, 0, 60, 50), _proj), [2], "off-screen B excluded")
	assert_eq(OrderLogic.same_type_in_rect(w, 0, 5, Rect2(0, 0, 600, 600), _proj), [5])
	assert_eq(OrderLogic.same_type_in_rect(w, 0, 7, Rect2(0, 0, 600, 600), _proj), [], "enemy id")


func test_multi_barracks_card_and_targets():
	var w := _w()
	var keys := CommandCard.buttons_for(w, 0, [2, 3]).map(func(x): return x.hotkey)
	assert_eq(keys, ["Q", "W"])
	assert_eq(CommandCard.train_target(w, [2, 3]), 2)
	w.step([Commands.train(0, 2, "militia")])
	assert_eq(CommandCard.train_target(w, [2, 3]), 3, "shortest queue")
	assert_eq(CommandCard.buttons_for(w, 0, [2, 3]).map(func(x): return x.hotkey), ["Q", "W", "X"])
	assert_eq(CommandCard.cancel_target(w, [2, 3]), 2)
	assert_eq(CommandCard.buttons_for(w, 0, [2, 4]), [], "mixed building types")


func test_all_full_disables_train():
	var w := _w()
	for b in [2, 3]:
		for i in Defs.QUEUE_MAX:
			w.step([Commands.train(0, b, "militia")])
	assert_eq(CommandCard.train_target(w, [2, 3]), -1)
	assert_false(CommandCard.buttons_for(w, 0, [2, 3])[0].enabled)


func test_incomplete_building_not_a_train_target():
	var w := _w()
	var f := w.spawn_building(0, "barracks", Vector2i(10, 20), false)
	assert_eq(CommandCard.train_target(w, [f.id]), -1)
	assert_eq(CommandCard.train_target(w, [f.id, 3]), 3)


func test_rally_commands_one_per_training_building():
	var w := _w()
	var cmds := OrderLogic.rally_commands(w, 0, [2, 3], Vector2i(15, 15))
	assert_eq(cmds.size(), 2)
	assert_eq(cmds.map(func(c): return c.building), [2, 3])
	assert_eq(OrderLogic.rally_commands(w, 0, [4], Vector2i(15, 15)), [], "shelter trains nothing")


func test_group_add_compatible_only():
	var w := _w()
	var g := ControlGroups.new()
	g.add(1, [5], w)
	assert_eq(g.recall(1, w), [5], "empty group takes the selection")
	g.add(1, [6], w)
	assert_eq(g.recall(1, w), [5, 6])
	g.add(1, [2], w)
	assert_eq(g.recall(1, w), [5, 6], "buildings don't join a unit group")
	g.add(2, [2], w)
	g.add(2, [3], w)
	g.add(2, [4], w)
	assert_eq(g.recall(2, w), [2, 3], "only same building type joins")
	g.add(3, [], w)
	assert_eq(g.recall(3, w), [])


func test_group_centre():
	var w := _w()
	var c: Variant = ControlGroups.centre(w, [5, 6])
	assert_eq(c, Vector2(7.5, 6.5))
	assert_eq(ControlGroups.centre(w, []), null)
	assert_eq(ControlGroups.centre(w, [999]), null)
