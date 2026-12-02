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
	var c := OrderLogic.order_for_right_click(_w(), 0, [1], 4, Vector2i(20, 20))
	assert_eq(c.type, "gather")
	assert_eq(c.target, 4)


func test_right_click_ground_is_move() -> void:
	var c := OrderLogic.order_for_right_click(_w(), 0, [1], -1, Vector2i(7, 8))
	assert_eq(c.type, "move")
	assert_eq(c.tile, Vector2i(7, 8))


func test_right_click_without_selection_does_nothing() -> void:
	assert_eq(OrderLogic.order_for_right_click(_w(), 0, [], -1, Vector2i(7, 8)), {})
