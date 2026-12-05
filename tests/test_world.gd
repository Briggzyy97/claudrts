extends TestCase


func test_match_setup_contents() -> void:
	var w := MatchSetup.create(1)
	var units := w.entities.values().filter(func(e): return e.kind == "unit" and e.owner >= 0)
	var hubs := w.entities.values().filter(func(e): return e.type == "hub")
	assert_eq(units.size(), 6)
	assert_eq(hubs.size(), 2)
	assert_eq(w.stock[0], Defs.START_STOCK)
	assert_eq(w.stock[1], Defs.START_STOCK)


func test_spawn_building_blocks_footprint() -> void:
	var w := World.new(GameMap.new(20), 1)
	var h := w.spawn_building(0, "hub", Vector2i(5, 5))
	assert_false(w.map.is_passable(Vector2i(7, 7)))
	assert_true(w.map.is_passable(Vector2i(8, 8)))
	assert_eq(h.pos, Vector2i(6500, 6500))


func test_remove_entity_unblocks() -> void:
	var w := World.new(GameMap.new(10), 1)
	var r := w.spawn_resource("scrap_heap", Vector2i(2, 2))
	w.remove_entity(r.id)
	assert_true(w.map.is_passable(Vector2i(2, 2)))
	assert_eq(w.get_entity(r.id), null)


func test_step_advances_tick() -> void:
	var w := MatchSetup.create(1)
	w.step([])
	assert_eq(w.tick, 1)


func test_command_ignores_foreign_and_missing_units() -> void:
	var w := World.new(GameMap.new(20), 2)
	var mine := w.spawn_unit(0, "scavenger", Vector2i(1, 1))
	var theirs := w.spawn_unit(1, "scavenger", Vector2i(2, 2))
	var hub := w.spawn_building(0, "hub", Vector2i(10, 10))
	assert_eq(w.owned_units(0, [mine.id, theirs.id, hub.id, 999]), [mine.id])


func test_unknown_command_ignored() -> void:
	var w := MatchSetup.create(1)
	var h := w.state_hash()
	var w2 := MatchSetup.create(1)
	w.step([{"type": "explode", "player": 0, "units": [1]}])
	w2.step([])
	assert_eq(w.state_hash(), w2.state_hash())
	assert_ne(h, w.state_hash())


func test_hash_same_seed_equal_different_seed_differs() -> void:
	assert_eq(MatchSetup.create(3).state_hash(), MatchSetup.create(3).state_hash())
	assert_ne(MatchSetup.create(3).state_hash(), MatchSetup.create(4).state_hash())


func test_malformed_commands_ignored() -> void:
	var w := MatchSetup.create(1)
	var w2 := MatchSetup.create(1)
	w.step([{"type": "move"}, {"type": "stop", "player": 0}, {"type": "gather", "units": 5, "player": 0}, {"units": [1]}])
	w2.step([])
	assert_eq(w.state_hash(), w2.state_hash())


func test_stock_independent_copies() -> void:
	var w := World.new(GameMap.new(10), 2)
	w.stock[0]["food"] = 5
	assert_eq(w.stock[1]["food"], 200)
	assert_eq(Defs.START_STOCK["food"], 200)


func test_group_ordered_into_pocket_ends_idle_beside_it() -> void:
	# 40x40 map; 3x3 pocket centred on (26,26) enclosed by a ring of ruins.
	var m := GameMap.new(40)
	for y in range(24, 29):
		for x in range(24, 29):
			if x == 24 or x == 28 or y == 24 or y == 28:
				m.set_terrain(Vector2i(x, y), GameMap.RUIN)
	var w := World.new(m, 1)
	var ids: Array = []
	for i in 12:
		ids.append(w.spawn_unit(0, "scavenger", Vector2i(2 + i % 4, 2 + i / 4)).id)
	w.step([Commands.move(0, ids, Vector2i(26, 26))])
	# 800 ticks became 1200 and radius 3 became 5: separation slows the jam outside the pocket (last unit idles ~tick 900).
	for i in 1200:
		w.step([])
	for id in ids:
		var u: Entity = w.get_entity(id)
		assert_eq(u.order, "idle")
		var t := Fx.to_tile(u.pos)
		assert_true(maxi(absi(t.x - 26), absi(t.y - 26)) <= 5, "unit %d ended at %s" % [id, t])


## Point-mirrored top-left tile of an entity (footprint-aware).
func _mirror_tile(size: int, e: Entity) -> Vector2i:
	var f := maxi(e.footprint, 1)
	return Vector2i(size - e.tile.x - f, size - e.tile.y - f)


func test_match_setup_point_symmetric() -> void:
	for seed in [1, 21]:
		var w := MatchSetup.create(seed)
		var size := w.map.size
		var ids := w.sorted_ids()
		for id in ids:
			var e: Entity = w.entities[id]
			if e.owner == 1:
				continue
			var want_owner := 1 if e.owner == 0 else -1
			var want_tile := _mirror_tile(size, e)
			var found := false
			for jd in ids:
				var o: Entity = w.entities[jd]
				if o.owner == want_owner and o.kind == e.kind and o.type == e.type and o.tile == want_tile:
					found = true
					break
			assert_true(found, "seed %d: no mirror for %s %s at %s" % [seed, e.kind, e.type, e.tile])
