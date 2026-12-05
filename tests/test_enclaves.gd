extends TestCase


func test_six_enclaves_three_mirrored_pairs() -> void:
	for seed in [1, 2, 3, 21]:
		var g := MapGenerator.generate(seed)
		assert_eq(g.enclaves.size(), 6)
		var by_tile := {}
		for e in g.enclaves:
			by_tile[e.tile] = e.type
		for e in g.enclaves:
			assert_eq(by_tile.get(Vector2i(125 - e.tile.x, 125 - e.tile.y), ""), e.type)
		var types := {}
		for e in g.enclaves:
			types[e.type] = true
		assert_eq(types.size(), 3)


func test_enclave_sites_passable_reachable_and_resource_free() -> void:
	for seed in [4, 5, 6]:
		var g := MapGenerator.generate(seed)
		assert_true(MapGenerator.enclaves_reachable(g.map, g.starts[0], g.enclaves))
		for e in g.enclaves:
			for dy in 3:
				for dx in 3:
					assert_true(g.map.is_passable(e.tile + Vector2i(dx, dy)))
			for r in g.resources:
				assert_true(Fx.dist(Fx.tile_center(r.tile), Fx.tile_center(e.tile + Vector2i(1, 1))) > 9000)


func test_match_setup_spawns_neutral_enclaves_with_five_guards() -> void:
	var w := MatchSetup.create(7)
	var encl := w.entities.values().filter(func(e): return Defs.building_def(e.type).get("enclave", false))
	assert_eq(encl.size(), 6)
	var tiles := {}
	for en in encl:
		assert_eq(en.owner, -1)
		var guards := w.entities.values().filter(func(u): return u.kind == "unit" and u.home_id == en.id)
		assert_eq(guards.size(), 5)
		assert_eq(guards.filter(func(u): return u.type == "warden").size(), 3)
		for u in guards:
			assert_false(tiles.has(u.tile))
			tiles[u.tile] = true


func test_enclaves_invulnerable_and_excluded_from_victory() -> void:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	var en := w.spawn_building(1, "rail_clan", Vector2i(20, 20))
	var m := w.spawn_unit(0, "militia", Vector2i(19, 21))
	w.step([Commands.attack(0, [m.id], en.id)])
	assert_eq(en.hp, 3000)
	assert_eq(w.winner, 0)
	w.damage(en, 500, m.id)
	assert_eq(en.hp, 3000)


func test_attack_on_enclave_rejected_and_never_auto_acquired() -> void:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	w.spawn_building(1, "hub", Vector2i(30, 30))
	var en := w.spawn_building(-1, "dam_wardens", Vector2i(20, 20))
	var m := w.spawn_unit(0, "militia", Vector2i(19, 21))
	w.step([Commands.attack(0, [m.id], en.id)])
	assert_eq(m.order, "idle")
	for i in 60:
		w.step([])
	assert_eq(m.order, "idle")
	assert_eq(en.hp, 3000)


func test_neutral_enclave_is_not_a_dropoff() -> void:
	var w := World.new(GameMap.new(40), 1)
	var en := w.spawn_building(-1, "dam_wardens", Vector2i(5, 5))
	assert_false(w.is_dropoff_for(en, "food"))
	en.owner = 0
	assert_true(w.is_dropoff_for(en, "food"))


func test_starting_guards_are_spread_around_the_ring() -> void:
	var w := MatchSetup.create(7)
	var checked := 0
	for id in w.sorted_ids():
		var en: Entity = w.get_entity(id)
		if en.kind != "building" or not Defs.building_def(en.type).get("enclave", false) or checked >= 3:
			continue
		checked += 1
		var ring := MatchSetup._ring_tiles(w.map, en.tile, en.footprint)
		var gs := w.entities.values().filter(func(u): return u.kind == "unit" and u.home_id == en.id)
		gs.sort_custom(func(a, b): return a.id < b.id)
		for i in gs.size():
			assert_eq(gs[i].tile, ring[i * 3])
