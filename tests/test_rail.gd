extends TestCase

const EN := Vector2i(20, 20)  # enclave top-left; footprint 20..22, ring 19..23


func _w() -> World:
	var w := World.new(GameMap.new(40), 2)
	w.stock[0] = {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 500}
	w.stock[1] = {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 500}
	w.spawn_building(0, "hub", Vector2i(2, 2))
	return w


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


## Owns a rail_clan enclave at EN with its trait active (the capturing unit is removed).
func _rail_world(with_trait: bool = true) -> Array:
	var w := _w()
	var en := w.spawn_building(-1, "rail_clan", EN)
	var cap := w.spawn_unit(0, "militia", EN + Vector2i(-1, 0))
	_run(w, Defs.CAPTURE_TICKS)
	assert_eq(en.owner, 0)
	if with_trait:
		w.step([Commands.research(0, en.id, "trait_rail_clan")])
		_run(w, 900)
		assert_true(w.has_research(0, "trait_rail_clan"))
	w.remove_entity(cap.id)
	return [w, en]


func _ring(top_left: Vector2i, size: int) -> Array:
	var out: Array = []
	for y in range(top_left.y - 1, top_left.y + size + 1):
		for x in range(top_left.x - 1, top_left.x + size + 1):
			if x == top_left.x - 1 or x == top_left.x + size or y == top_left.y - 1 or y == top_left.y + size:
				out.append(Vector2i(x, y))
	return out


func _near_hub(w: World, n: int) -> Array:
	var ids: Array = []
	for i in n:
		var u := w.spawn_unit(0, "militia", Vector2i(5 + i % 3, 5 + i / 3))
		u.order = "move"
		u.path = [Vector2i(30, 30)]
		u.gather_res = "scrap"
		u.gather_state = "to_resource"
		ids.append(u.id)
	return ids


func test_rail_moves_units_between_own_stations() -> void:
	var r := _rail_world()
	var w: World = r[0]
	var en: Entity = r[1]
	var ids := _near_hub(w, 3)
	var t0 := w.tick
	w.step([Commands.rail(0, ids, en.id)])
	var ring := _ring(EN, 3)
	var seen: Array = []
	for i in ids.size():
		var u: Entity = w.get_entity(ids[i])
		assert_eq(u.tile, ring[i])  # ascending ring order (y then x)
		assert_eq(u.pos, Fx.tile_center(ring[i]))
		assert_eq(u.prev_pos, u.pos)
		assert_eq(u.order, "idle")
		assert_eq(u.path.size(), 0)
		assert_false(u.path_pending)
		assert_eq(u.gather_res, "")
		assert_false(seen.has(u.tile))
		seen.append(u.tile)
	assert_eq(w.rail_ready_at[0], t0 + Defs.RAIL_COOLDOWN)


func test_rail_requires_active_trait_and_cooldown() -> void:
	var r := _rail_world(false)
	var w: World = r[0]
	var en: Entity = r[1]
	var ids := _near_hub(w, 2)
	w.step([Commands.rail(0, ids, en.id)])
	assert_eq(w.get_entity(ids[0]).tile, Vector2i(5, 5))  # inactive: nothing
	assert_eq(w.rail_ready_at[0], 0)
	var r2 := _rail_world()
	w = r2[0]
	en = r2[1]
	ids = _near_hub(w, 2)
	w.step([Commands.rail(0, ids, en.id)])
	assert_eq(w.get_entity(ids[0]).tile, _ring(EN, 3)[0])
	var hub := w.owned_building(0, 1)
	# Send them back by rail: the hub is a valid destination, but cooldown blocks it.
	w.step([Commands.rail(0, ids, hub.id)])
	assert_eq(w.get_entity(ids[0]).tile, _ring(EN, 3)[0])
	_run(w, Defs.RAIL_COOLDOWN - 3)
	w.step([Commands.rail(0, ids, hub.id)])  # still one tick early
	assert_eq(w.get_entity(ids[0]).tile, _ring(EN, 3)[0])
	w.step([Commands.rail(0, ids, hub.id)])
	assert_true(Fx.to_tile(w.get_entity(ids[0]).pos).distance_to(Vector2(3, 3)) < 6.0)
	assert_ne(w.get_entity(ids[0]).tile, _ring(EN, 3)[0])


func test_rail_only_boards_units_near_another_station() -> void:
	var r := _rail_world()
	var w: World = r[0]
	var en: Entity = r[1]
	var near: int = _near_hub(w, 1)[0]
	var far := w.spawn_unit(0, "militia", Vector2i(12, 12)).id  # >3 tiles from any station
	var at_dest := w.spawn_unit(0, "militia", Vector2i(24, 22)).id  # near the destination only
	w.step([Commands.rail(0, [near, far, at_dest], en.id)])
	assert_eq(w.get_entity(far).tile, Vector2i(12, 12))
	assert_eq(w.get_entity(at_dest).tile, Vector2i(24, 22))
	assert_eq(w.get_entity(near).tile, _ring(EN, 3)[0])


func test_rail_caps_and_partial_when_ring_full() -> void:
	var r := _rail_world()
	var w: World = r[0]
	var en: Entity = r[1]
	var ids: Array = []
	for i in 12:
		ids.append(w.spawn_unit(0, "militia", Vector2i(5 + i % 3, 4 + i / 3)).id)
	w.step([Commands.rail(0, ids, en.id)])
	var moved := 0
	for i in 12:
		if w.get_entity(ids[i]).tile.x >= 19:
			moved += 1
			assert_true(i < 10)  # first 10 by id
	assert_eq(moved, 10)
	# Ring with only 4 free tiles.
	r = _rail_world()
	w = r[0]
	en = r[1]
	var ring := _ring(EN, 3)
	for i in range(4, ring.size()):
		w.map.set_blocked(ring[i], true)
	ids = _near_hub(w, 6)
	w.step([Commands.rail(0, ids, en.id)])
	moved = 0
	for i in 6:
		var u: Entity = w.get_entity(ids[i])
		if u.tile.x >= 19:
			moved += 1
			assert_eq(u.tile, ring[i])
		else:
			assert_eq(u.order, "move")  # units that don't fit are untouched
	assert_eq(moved, 4)
	assert_eq(w.rail_ready_at[0], w.tick - 1 + Defs.RAIL_COOLDOWN)


func test_rail_rejects_enemy_or_neutral_station() -> void:
	var r := _rail_world()
	var w: World = r[0]
	var neutral := w.spawn_building(-1, "signal_keepers", Vector2i(30, 30))
	var enemy := w.spawn_building(1, "hub", Vector2i(30, 5))
	var ids := _near_hub(w, 2)
	w.step([Commands.rail(0, ids, neutral.id)])
	w.step([Commands.rail(0, ids, enemy.id)])
	assert_eq(w.get_entity(ids[0]).tile, Vector2i(5, 5))
	assert_eq(w.rail_ready_at[0], 0)
	var unfinished := w.spawn_building(0, "hub", Vector2i(30, 15), false)
	w.step([Commands.rail(0, ids, unfinished.id)])
	assert_eq(w.get_entity(ids[0]).tile, Vector2i(5, 5))
