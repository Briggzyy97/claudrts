extends TestCase

const RUIN_TYPES := ["ruin_wall_a", "ruin_wall_b", "ruin_slab", "ruin_pillar"]


func _gen_map() -> GameMap:
	return MapGenerator.generate(3).map


func _tiles_of(map: GameMap, kind: int) -> Array:
	var out := []
	for y in map.size:
		for x in map.size:
			if map.get_terrain(Vector2i(x, y)) == kind:
				out.append(Vector2i(x, y))
	return out


func _water_adjacent(map: GameMap, t: Vector2i) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nb: Vector2i = t + d
		if map.in_bounds(nb) and map.get_terrain(nb) == GameMap.WATER:
			return true
	return false


func test_props_deterministic() -> void:
	var a := _gen_map()
	var b := _gen_map()
	var nonempty := 0
	for y in range(0, a.size, 3):
		for x in range(0, a.size, 3):
			var t := Vector2i(x, y)
			var pa := TerrainLogic.props_for_tile(a, t)
			assert_eq(pa, TerrainLogic.props_for_tile(a, t), "same map %s" % t)
			assert_eq(pa, TerrainLogic.props_for_tile(b, t), "same seed %s" % t)
			if not pa.is_empty():
				nonempty += 1
	assert_true(nonempty > 50, "plenty of props (%d tiles)" % nonempty)


func test_no_props_on_water() -> void:
	var map := _gen_map()
	var water := _tiles_of(map, GameMap.WATER)
	assert_true(water.size() > 10, "map has water")
	for t in water:
		assert_eq(TerrainLogic.props_for_tile(map, t), [], "water %s" % t)


func test_ruin_tile_gets_ruin_piece() -> void:
	var map := _gen_map()
	var ruins := _tiles_of(map, GameMap.RUIN)
	assert_true(ruins.size() > 10, "map has ruins")
	for t in ruins:
		var n := 0
		for p in TerrainLogic.props_for_tile(map, t):
			assert_true(NatureModels.PROPS.has(p.type), "known prop %s" % p.type)
			if RUIN_TYPES.has(p.type):
				n += 1
		assert_eq(n, 1, "one ruin piece on %s" % t)


func test_reeds_only_near_water() -> void:
	var map := _gen_map()
	var reeds := 0
	for y in map.size:
		for x in map.size:
			var t := Vector2i(x, y)
			for p in TerrainLogic.props_for_tile(map, t):
				if p.type == "reeds":
					reeds += 1
					assert_true(_water_adjacent(map, t), "reeds at %s are next to water" % t)
					assert_eq(map.get_terrain(t), GameMap.OPEN, "reeds on grass")
	assert_true(reeds > 0, "some reeds")


func test_props_stay_inside_tile() -> void:
	var map := _gen_map()
	for y in range(0, map.size, 2):
		for x in range(0, map.size, 2):
			for p in TerrainLogic.props_for_tile(map, Vector2i(x, y)):
				var o: Vector3 = p.offset
				assert_eq(o.y, 0.0, "props sit on the ground")
				assert_true(absf(o.x) <= 0.5 and absf(o.z) <= 0.5, "offset %s inside tile" % o)


func test_ground_color_varies() -> void:
	var map := GameMap.new(32)  # all OPEN (grass)
	var seen := {}
	for sy in 64:
		for sx in 64:
			var c := TerrainLogic.ground_color(map, Vector2i(sx, sy))
			seen[c] = true
			assert_true(c.g >= c.r * 0.8, "grass hue %s" % c)
	assert_true(seen.size() >= 3, "%d distinct colours" % seen.size())


func test_props_hidden_under_building() -> void:
	var map := GameMap.new(8)
	for y in 8:
		for x in 8:
			map.set_terrain(Vector2i(x, y), GameMap.RUBBLE)  # every rubble tile gets props
	var mv := MapView.new()
	mv.build(map)
	var t := Vector2i(3, 3)
	var tiles := [t, t + Vector2i(1, 0), t + Vector2i(0, 1), t + Vector2i(1, 1)]
	var before := {}
	for k in tiles:
		before[k] = mv.visible_prop_count(k)
		assert_true(before[k] > 0, "props on %s" % k)
	var outside := mv.visible_prop_count(Vector2i(5, 3))
	mv.set_footprint_occupied(t, 2, true)
	for k in tiles:
		assert_eq(mv.visible_prop_count(k), 0, "hidden on %s" % k)
	assert_eq(mv.visible_prop_count(Vector2i(5, 3)), outside, "outside the footprint untouched")
	mv.set_footprint_occupied(t, 2, false)
	for k in tiles:
		assert_eq(mv.visible_prop_count(k), before[k], "restored on %s" % k)
	mv.free()


func _lake_view() -> MapView:
	var map := GameMap.new(12)
	for y in range(3, 8):
		for x in range(3, 8):
			map.set_terrain(Vector2i(x, y), GameMap.WATER)
	var mv := MapView.new()
	mv.build(map)
	return mv


func test_water_shore_values() -> void:
	var mv := _lake_view()
	var arrays := mv.water.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	assert_true(verts.size() > 0, "water mesh has vertices")
	var seen_centre := false
	for i in verts.size():
		var v := verts[i]
		if is_equal_approx(v.x, 3.0) or is_equal_approx(v.x, 8.0) or is_equal_approx(v.z, 3.0) or is_equal_approx(v.z, 8.0):
			assert_true(cols[i].r <= 0.05, "rim vertex %s shore %f" % [v, cols[i].r])
		if is_equal_approx(v.x, 5.0) and is_equal_approx(v.z, 5.0):
			seen_centre = true
			assert_true(cols[i].r >= 0.95, "centre shore %f" % cols[i].r)
	assert_true(seen_centre, "centre vertex exists")
	mv.free()


func test_water_material_is_shader() -> void:
	var mv := _lake_view()
	assert_eq(mv.water.name, &"Water", "node name")
	var mat := mv.water.material_override as ShaderMaterial
	assert_true(mat != null, "material_override is a ShaderMaterial")
	if mat != null:
		assert_true(mat.shader.resource_path.ends_with("water.gdshader"), "water shader path")
	mv.free()
