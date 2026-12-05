extends TestCase


func _w() -> World:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_unit(0, "scavenger", Vector2i(2, 2))
	w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	w.spawn_unit(1, "scavenger", Vector2i(3, 3))
	w.spawn_resource("scrap_heap", Vector2i(20, 20))
	w.spawn_building(0, "hub", Vector2i(30, 30))
	return w


func _proj(v: Vector3) -> Vector2:
	return Vector2(v.x * 10.0, v.z * 10.0)


func test_box_selects_only_own_units_inside() -> void:
	assert_eq(OrderLogic.units_in_rect(_w(), 0, Rect2(0, 0, 50, 50), _proj), [1])


func test_entity_at_resource_and_building_footprint() -> void:
	var w := _w()
	assert_eq(OrderLogic.entity_at(w, Vector2(20.5, 20.5)), 4)
	assert_eq(OrderLogic.entity_at(w, Vector2(32.2, 30.1)), 5)
	assert_eq(OrderLogic.entity_at(w, Vector2(15.5, 35.5)), -1)


func test_right_click_resource_is_gather() -> void:
	var c: Dictionary = OrderLogic.order_for_right_click(_w(), 0, [1], 4, Vector2i(20, 20))[0]
	assert_eq(c.type, "gather")
	assert_eq(c.target, 4)


func test_right_click_ground_is_move() -> void:
	var c: Dictionary = OrderLogic.order_for_right_click(_w(), 0, [1], -1, Vector2i(7, 8))[0]
	assert_eq(c.type, "move")
	assert_eq(c.tile, Vector2i(7, 8))


func test_right_click_without_selection_does_nothing() -> void:
	assert_eq(OrderLogic.order_for_right_click(_w(), 0, [], -1, Vector2i(7, 8)), [])


## Resource at (20,20) with an own unit standing just west of it (tile 19) and an
## enemy unit just east of it (tile 21).
func _shadow_world(unit_x: int) -> World:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_resource("scrap_heap", Vector2i(20, 20))  # id 1
	var u := w.spawn_unit(0, "scavenger", Vector2i(19, 20))  # id 2
	u.pos = Vector2i(unit_x, 20500)
	var e := w.spawn_unit(1, "scavenger", Vector2i(21, 20))  # id 3
	e.pos = Vector2i(21050, 20500)
	return w


func test_right_click_on_resource_tile_beats_nearer_unit() -> void:
	var w := _shadow_world(19900)
	var g := Vector2(20.1, 20.5)  # 200 milli from the unit, 400 from the resource
	assert_eq(OrderLogic.entity_at(w, g), 1, "click point inside the resource tile wins")
	assert_eq(OrderLogic.entity_at(w, g, 700, ["resource"]), 1)
	assert_eq(OrderLogic.right_click_target(w, g), 1)
	var c: Dictionary = OrderLogic.order_for_right_click(w, 0, [2], OrderLogic.right_click_target(w, g), Vector2i(20, 20))[0]
	assert_eq(c.type, "gather")


func test_left_click_selects_own_unit_shadowed_by_resource() -> void:
	var w := _shadow_world(19950)
	var g := Vector2(20.3, 20.5)  # 200 milli from the resource, 350 from the unit
	assert_eq(OrderLogic.entity_at(w, g, 700, ["unit"], 0), 2)
	assert_eq(OrderLogic.left_click_unit(w, 0, g), 2)
	# An enemy unit is never picked for selection, even when it is nearer (450 vs 650 milli).
	assert_eq(OrderLogic.left_click_unit(w, 0, Vector2(20.6, 20.5)), 2)
	assert_eq(OrderLogic.left_click_unit(w, 1, Vector2(20.6, 20.5)), 3)
	assert_eq(OrderLogic.left_click_unit(w, 0, Vector2(30.5, 30.5)), -1)


func test_right_click_on_ground_falls_back_to_any_entity() -> void:
	var w := _shadow_world(19500)
	assert_eq(OrderLogic.right_click_target(w, Vector2(19.4, 20.5)), 2)
	assert_eq(OrderLogic.right_click_target(w, Vector2(5.5, 5.5)), -1)
