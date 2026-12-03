extends TestCase


func _w() -> World:
	return World.new(GameMap.new(32), 1)


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


func test_unit_moves_at_speed() -> void:
	var w := _w()
	var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
	w.step([Commands.move(0, [u.id], Vector2i(10, 0))])
	assert_eq(u.pos, Vector2i(560, 500))


func test_unit_arrives_and_idles() -> void:
	var w := _w()
	var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
	w.step([Commands.move(0, [u.id], Vector2i(10, 0))])
	_run(w, 200)
	assert_eq(u.pos, Fx.tile_center(Vector2i(10, 0)))
	assert_eq(u.order, "idle")


func test_move_to_water_stops_nearby() -> void:
	var w := _w()
	w.map.set_terrain(Vector2i(10, 0), GameMap.WATER)
	var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
	w.step([Commands.move(0, [u.id], Vector2i(10, 0))])
	_run(w, 300)
	assert_eq(Fx.to_tile(u.pos), Vector2i(9, 0))
	assert_eq(u.order, "idle")


func test_stop_halts() -> void:
	var w := _w()
	var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
	w.step([Commands.move(0, [u.id], Vector2i(20, 0))])
	_run(w, 5)
	w.step([Commands.stop(0, [u.id])])
	var p := u.pos
	_run(w, 10)
	assert_eq(u.pos, p)
	assert_eq(u.order, "idle")


func test_cannot_move_enemy_unit() -> void:
	var w := World.new(GameMap.new(32), 2)
	var u := w.spawn_unit(1, "scavenger", Vector2i(0, 0))
	w.step([Commands.move(0, [u.id], Vector2i(10, 0))])
	assert_eq(u.order, "idle")


func test_group_move_all_arrive() -> void:
	var w := _w()
	var ids := []
	for i in 12:
		ids.append(w.spawn_unit(0, "scavenger", Vector2i(i, 5)).id)
	w.step([Commands.move(0, ids, Vector2i(20, 20))])
	_run(w, 600)
	for id in ids:
		assert_eq(w.get_entity(id).order, "idle")


func test_duplicate_ids_deduped() -> void:
	var w := _w()
	var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
	assert_eq(w.owned_units(0, [u.id, u.id, u.id]), [u.id])


func test_move_offmap_clamps_to_edge() -> void:
	var w := _w()
	var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
	w.step([Commands.move(0, [u.id], Vector2i(500, 0))])
	assert_eq(u.order, "move")
	_run(w, 1000)
	assert_eq(Fx.to_tile(u.pos), Vector2i(31, 0))
	assert_eq(u.order, "idle")


func test_move_invalid_tile_ignored() -> void:
	var w := _w()
	var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
	w.step([{"type": "move", "player": 0, "units": [u.id], "tile": "bad"}])
	assert_eq(u.order, "idle")


func test_leftover_carries_across_waypoints() -> void:
	var w := _w()
	var u := w.spawn_unit(0, "scavenger", Vector2i(0, 0))
	u.order = "move"
	u.path = [Vector2i(1, 0), Vector2i(2, 0)]
	u.pos = Vector2i(1480, 500)
	Movement.update(w)

	assert_eq(u.pos, Vector2i(1540, 500))


func _in_rect(t: Vector2i, top_left: Vector2i, size: int) -> bool:
	return t.x >= top_left.x and t.x < top_left.x + size and t.y >= top_left.y and t.y < top_left.y + size


func test_building_placed_on_route_is_walked_around() -> void:
	var w := _w()
	var u := w.spawn_unit(0, "scavenger", Vector2i(2, 10))
	w.step([Commands.move(0, [u.id], Vector2i(28, 10))])
	_run(w, 60)  # ~3.6 tiles along, path already planned straight through x=14..16
	var top_left := Vector2i(14, 9)
	w.spawn_building(0, "barracks", top_left)
	var inside := 0
	for i in 600:
		w.step([])
		if _in_rect(Fx.to_tile(u.pos), top_left, 3):
			inside += 1
	assert_eq(inside, 0)
	assert_eq(u.tile, Vector2i(28, 10))
	assert_eq(u.order, "idle")


func test_unit_inside_new_footprint_is_nudged_out_and_arrives() -> void:
	var w := _w()
	var u := w.spawn_unit(0, "scavenger", Vector2i(2, 10))
	w.step([Commands.move(0, [u.id], Vector2i(28, 10))])
	_run(w, 100)  # around x = 8
	var top_left := Fx.to_tile(u.pos) - Vector2i(1, 1)
	w.spawn_building(0, "barracks", top_left)
	w.step([])
	assert_true(w.map.is_passable(Fx.to_tile(u.pos)))
	var inside := 0
	for i in 600:
		w.step([])
		if _in_rect(Fx.to_tile(u.pos), top_left, 3):
			inside += 1
	assert_eq(inside, 0)
	assert_eq(u.tile, Vector2i(28, 10))
	assert_eq(u.order, "idle")


func test_idle_unit_inside_new_footprint_is_nudged_out() -> void:
	var w := _w()
	var u := w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	w.spawn_building(0, "wall", Vector2i(10, 10))
	w.step([])
	assert_eq(u.tile, Vector2i(10, 9))  # nearest passable: lower y first
	assert_eq(u.pos, Fx.tile_center(Vector2i(10, 9)))
	assert_eq(u.order, "idle")
