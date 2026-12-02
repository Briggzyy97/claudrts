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
	for seed in [3, 4, 5, 6]:
		var g := MapGenerator.generate(seed)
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


func test_resource_composition_distance_and_mirroring() -> void:
	for seed in [1, 2, 3, 4, 5, 6, 7, 8]:
		var g := MapGenerator.generate(seed)
		var size: int = g.map.size
		assert_eq(g.resources.size(), 66, "total count seed %d" % seed)
		var counts: Dictionary = {}
		var by_tile: Dictionary = {}
		for r in g.resources:
			counts[r.type] = counts.get(r.type, 0) + 1
			by_tile[r.tile] = r.type
			for s in g.starts:
				assert_true((r.tile - s).length_squared() >= 25, "resource too close to start, seed %d" % seed)
		assert_eq(by_tile.size(), 66, "distinct tiles seed %d" % seed)
		assert_true(counts.get("food_crop", 0) >= 16, "food seed %d" % seed)
		assert_true(counts.get("scrap_heap", 0) >= 16, "scrap seed %d" % seed)
		assert_true(counts.get("fuel_well", 0) >= 6, "fuel seed %d" % seed)
		assert_true(counts.get("tech_cache", 0) >= 4, "tech seed %d" % seed)
		for r in g.resources:
			var m := Vector2i(size - 1 - r.tile.x, size - 1 - r.tile.y)
			assert_eq(by_tile.get(m, ""), r.type, "mirror seed %d" % seed)


func test_starts_connected_false_when_walled() -> void:
	var m := GameMap.new(8)
	for y in 8:
		m.set_terrain(Vector2i(4, y), GameMap.WATER)
	assert_false(MapGenerator.starts_connected(m, Vector2i(1, 1), Vector2i(6, 6)))
	m.set_terrain(Vector2i(4, 3), GameMap.OPEN)
	assert_true(MapGenerator.starts_connected(m, Vector2i(1, 1), Vector2i(6, 6)))


## Seals every attempt with a point-symmetric water band on the anti-diagonal.
func _wall_off(m: GameMap) -> void:
	for y in m.size:
		for x in m.size:
			var s := x + y
			if s >= m.size - 2 and s <= m.size:
				m.set_terrain(Vector2i(x, y), GameMap.WATER)


func test_all_attempts_disconnected_carves_corridor() -> void:
	var g := MapGenerator._generate(7, 128, 3, _wall_off)
	var m: GameMap = g.map
	assert_true(MapGenerator.starts_connected(m, g.starts[0], g.starts[1]))
	for y in m.size:
		for x in m.size:
			if m.get_terrain(Vector2i(x, y)) != m.get_terrain(Vector2i(m.size - 1 - x, m.size - 1 - y)):
				assert_true(false, "asymmetric at %d,%d" % [x, y])
				return
	# Corridor is 3 wide where it crosses the band.
	for dy in [-1, 0, 1]:
		assert_eq(m.get_terrain(Vector2i(111, 16 + dy)), GameMap.OPEN)
	# Resources stay on open tiles, mirrored, and never block the corridor once spawned.
	var by_tile: Dictionary = {}
	for r in g.resources:
		assert_eq(m.get_terrain(r.tile), GameMap.OPEN)
		by_tile[r.tile] = r.type
	for r in g.resources:
		assert_eq(by_tile.get(Vector2i(m.size - 1 - r.tile.x, m.size - 1 - r.tile.y), ""), r.type)
	var w := World.new(m, 2)
	for r in g.resources:
		w.spawn_resource(r.type, r.tile)
	assert_true(m.region_of(g.starts[0]) >= 0)
	assert_eq(m.region_of(g.starts[0]), m.region_of(g.starts[1]))
	assert_eq(g.map.terrain, MapGenerator._generate(7, 128, 3, _wall_off).map.terrain)
