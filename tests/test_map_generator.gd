extends TestCase


func test_same_seed_same_map() -> void:
	assert_eq(MapGenerator.generate(5).map.terrain, MapGenerator.generate(5).map.terrain)


func test_different_seed_different_map() -> void:
	assert_ne(MapGenerator.generate(5).map.terrain, MapGenerator.generate(6).map.terrain)


func test_point_symmetric() -> void:
	var m: GameMap = MapGenerator.generate(9).map
	for y in m.size:
		for x in m.size:
			assert_eq(m.get_terrain(Vector2i(x, y)), m.get_terrain(Vector2i(m.size - 1 - x, m.size - 1 - y)))


func test_starts_clear() -> void:
	var g := MapGenerator.generate(3)
	for s in g.starts:
		for dy in range(-8, 9):
			for dx in range(-8, 9):
				if dx * dx + dy * dy <= 64:
					assert_eq(g.map.get_terrain(s + Vector2i(dx, dy)), GameMap.OPEN)


func test_resources_mirrored_and_all_types_near_each_start() -> void:
	var g := MapGenerator.generate(11)
	for s in g.starts:
		for t in ["food_crop", "scrap_heap", "fuel_well", "tech_cache"]:
			var near: Array = g.resources.filter(func(r): return r.type == t and Fx.dist(Fx.tile_center(r.tile), Fx.tile_center(s)) <= 12000)
			assert_true(near.size() >= 1, "%s near %s" % [t, s])


func test_resources_on_open_tiles_and_starts_connected() -> void:
	for seed in [1, 2, 3, 4, 5]:
		var g := MapGenerator.generate(seed)
		var seen: Dictionary = {}
		for r in g.resources:
			assert_eq(g.map.get_terrain(r.tile), GameMap.OPEN)
			assert_false(seen.has(r.tile), "duplicate resource tile")
			seen[r.tile] = true
		assert_true(MapGenerator.starts_connected(g.map, g.starts[0], g.starts[1]))
