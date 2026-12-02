class_name MapView
extends Node3D
## Static terrain rendering. Built once from the GameMap; reads only.
## Tile (x, y) maps to world Vector3(x + 0.5, 0, y + 0.5); 1 tile = 1 metre.

const WATER_Y := -0.12
const WATER_SCALE := 1.25  # overlap neighbouring ground so no gaps show at the banks
const RUBBLE_PER_TILE := 3

const COL_GRASS_A := Color("#6f8f3e")
const COL_GRASS_B := Color("#b3a660")  # sun-dried patches
const COL_GRASS_LUSH := Color("#5f8a3c")  # near water
const COL_RUBBLE_GROUND := Color("#a08f72")
const COL_RUIN_GROUND := Color("#8d8a80")
const COL_WATER := Color("#2f7d8f")

var ground: MeshInstance3D
var water: MultiMeshInstance3D
var rubble: MultiMeshInstance3D
var ruins: MultiMeshInstance3D


## Stable 0..1 pseudo-random value for a tile (view-only; not part of the sim).
static func tile_hash(t: Vector2i, salt: int = 0) -> float:
	var h: int = (t.x * 73856093) ^ (t.y * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0


func build(map: GameMap) -> void:
	for c in get_children():
		c.queue_free()
	add_child(_build_outskirts(map))
	ground = _build_ground(map)
	add_child(ground)
	water = _build_water(map)
	add_child(water)
	rubble = _build_rubble(map)
	add_child(rubble)
	ruins = _build_ruins(map)
	add_child(ruins)


func _tile_ground_color(map: GameMap, t: Vector2i, noise: FastNoiseLite) -> Color:
	match map.get_terrain(t):
		GameMap.RUBBLE:
			return COL_RUBBLE_GROUND.lerp(COL_GRASS_B, 0.25 * tile_hash(t, 1))
		GameMap.RUIN:
			return COL_RUIN_GROUND.lerp(COL_GRASS_A, 0.2 * tile_hash(t, 2))
		GameMap.WATER:
			return COL_GRASS_LUSH
	var n := noise.get_noise_2d(t.x, t.y) * 0.5 + 0.5
	var c := COL_GRASS_A.lerp(COL_GRASS_B, clampf(n * 1.3 - 0.15, 0.0, 1.0))
	c = c.darkened(0.06 * tile_hash(t, 3))
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nb: Vector2i = t + d
		if map.in_bounds(nb) and map.get_terrain(nb) == GameMap.WATER:
			return c.lerp(COL_GRASS_LUSH, 0.6)
	return c


## Large plane around the playable area so the map edge never shows a void.
func _build_outskirts(map: GameMap) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(map.size * 6, map.size * 6)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COL_GRASS_A.lerp(COL_RUBBLE_GROUND, 0.5).darkened(0.25)
	mat.roughness = 1.0
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Outskirts"
	mi.mesh = plane
	mi.position = Vector3(map.size * 0.5, -0.4, map.size * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## One mesh for the whole ground: a shared 129x129 vertex grid with colours averaged
## from the surrounding tiles (smooth blending), and holes where water is.
func _build_ground(map: GameMap) -> MeshInstance3D:
	var n := map.size
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.06
	var tile_cols: Array[Color] = []
	tile_cols.resize(n * n)
	for y in n:
		for x in n:
			tile_cols[y * n + x] = _tile_ground_color(map, Vector2i(x, y), noise)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var vn := n + 1
	verts.resize(vn * vn)
	normals.resize(vn * vn)
	colors.resize(vn * vn)
	for vy in vn:
		for vx in vn:
			var sum := Color(0, 0, 0, 0)
			var cnt := 0
			for oy in [-1, 0]:
				for ox in [-1, 0]:
					var tx: int = vx + ox
					var ty: int = vy + oy
					if tx >= 0 and ty >= 0 and tx < n and ty < n:
						sum += tile_cols[ty * n + tx]
						cnt += 1
			var i := vy * vn + vx
			verts[i] = Vector3(vx, 0.0, vy)
			normals[i] = Vector3.UP
			colors[i] = sum / float(cnt)
	for y in n:
		for x in n:
			if map.get_terrain(Vector2i(x, y)) == GameMap.WATER:
				continue
			var a := y * vn + x
			var b := a + 1
			var c := a + vn
			var d := c + 1
			indices.append_array([a, b, c, b, d, c])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = mesh
	return mi


func _multimesh(mesh: Mesh, count: int, use_colors: bool, node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	return mmi


func _tiles_of(map: GameMap, kind: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in map.size:
		for x in map.size:
			if map.get_terrain(Vector2i(x, y)) == kind:
				out.append(Vector2i(x, y))
	return out


func _build_water(map: GameMap) -> MultiMeshInstance3D:
	var tiles := _tiles_of(map, GameMap.WATER)
	var plane := PlaneMesh.new()
	plane.size = Vector2(WATER_SCALE, WATER_SCALE)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COL_WATER
	mat.roughness = 0.08
	mat.metallic = 0.3
	mat.metallic_specular = 0.8
	plane.material = mat
	var mmi := _multimesh(plane, tiles.size(), false, "Water")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in tiles.size():
		var t := tiles[i]
		mmi.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(t.x + 0.5, WATER_Y, t.y + 0.5)))
	return mmi


func _build_rubble(map: GameMap) -> MultiMeshInstance3D:
	var tiles := _tiles_of(map, GameMap.RUBBLE)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	box.material = mat
	var mmi := _multimesh(box, tiles.size() * RUBBLE_PER_TILE, true, "Rubble")
	var k := 0
	for t in tiles:
		for j in RUBBLE_PER_TILE:
			var s := j * 7 + 11
			var sx := 0.18 + 0.3 * tile_hash(t, s)
			var sz := 0.18 + 0.3 * tile_hash(t, s + 1)
			var sy := 0.1 + 0.22 * tile_hash(t, s + 2)
			var ox := (tile_hash(t, s + 3) - 0.5) * 0.6
			var oz := (tile_hash(t, s + 4) - 0.5) * 0.6
			var rot := tile_hash(t, s + 5) * TAU
			var basis := Basis(Vector3.UP, rot).rotated(Vector3(1, 0, 1).normalized(), (tile_hash(t, s + 6) - 0.5) * 0.4)
			basis = basis * Basis.from_scale(Vector3(sx, sy, sz))
			mmi.multimesh.set_instance_transform(k, Transform3D(basis, Vector3(t.x + 0.5 + ox, sy * 0.35, t.y + 0.5 + oz)))
			var shade := tile_hash(t, s + 7)
			var col := Color("#8a7d6a").lerp(Color("#b5aa98"), shade)
			if tile_hash(t, s + 8) > 0.8:
				col = Color("#8c5a3c")  # rusted metal
			mmi.multimesh.set_instance_color(k, col)
			k += 1
	return mmi


func _build_ruins(map: GameMap) -> MultiMeshInstance3D:
	var tiles := _tiles_of(map, GameMap.RUIN)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.85
	box.material = mat
	var mmi := _multimesh(box, tiles.size(), true, "Ruins")
	for i in tiles.size():
		var t := tiles[i]
		var h := 1.0 + 4.5 * pow(tile_hash(t, 20), 1.6)
		var w := 0.86 + 0.12 * tile_hash(t, 21)
		var basis := Basis.from_scale(Vector3(w, h, w))
		mmi.multimesh.set_instance_transform(i, Transform3D(basis, Vector3(t.x + 0.5, h * 0.5, t.y + 0.5)))
		var col := Color("#9c978c").lerp(Color("#c9c3b4"), tile_hash(t, 22))
		if tile_hash(t, 23) > 0.7:
			col = col.lerp(Color("#6f8a4a"), 0.45)  # overgrown
		mmi.multimesh.set_instance_color(i, col)
	return mmi
