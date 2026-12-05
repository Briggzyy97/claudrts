class_name MapView
extends Node3D
## Static terrain rendering. Built once from the GameMap; reads only.
## Tile (x, y) maps to world Vector3(x + 0.5, 0, y + 0.5); 1 tile = 1 metre.
## Ground: vertex-coloured quarter-tile quads (TerrainLogic colours, same-colour runs
## merged along rows) in CHUNK x CHUNK tile meshes; water tiles sink to a bed with
## stepped voxel banks. Props and ruin pieces: one MultiMesh per voxel model type.

const CHUNK := 16
const PROP_CHUNK := 32
const BED_Y := -0.25
const LEDGE_Y := -0.125
const LEDGE_W := 0.125
const WATER_Y := -0.1
const WATER_SHADER := preload("res://shaders/water.gdshader")
const OUTSKIRTS_RING := 4  # tiles of wasteland ground around the map
const CLIFF_DROP := 1.0

const COL_WATER := Color("#2f7d8f")
const COL_BANK: Array[Color] = [Color("#6b5638"), Color("#75603f")]
const COL_BANK_LOW := Color("#4f4330")
const COL_CLIFF: Array[Color] = [Color("#4e4a3c"), Color("#58533f"), Color("#454236")]
const COL_LOWLAND := Color("#3c3b31")
## Types whose instances cast shadows (the small props don't, for speed).
const SHADOW_PROPS := ["ruin_wall_a", "ruin_wall_b", "ruin_slab", "ruin_pillar", "reeds"]

var ground: Node3D  # chunk MeshInstance3Ds
var water: MeshInstance3D
var props: Dictionary = {}  # "type@cx,cy" (prop type and PROP_CHUNK cell) -> MultiMeshInstance3D

var _prop_xforms: Dictionary = {}  # props key -> Array[Transform3D] (as placed)
## props key -> PackedByteArray, 1 = instance shown. Mirrors what was sent to the
## MultiMesh (the headless dummy renderer doesn't store instance transforms).
var _prop_shown: Dictionary = {}
var _tile_props: Dictionary = {}  # Vector2i -> Array of [props key, instance index]
var _occupied: Dictionary = {}  # Vector2i -> number of footprints covering it
var _map: GameMap


## Stable 0..1 pseudo-random value for a tile (view-only; not part of the sim).
static func tile_hash(t: Vector2i, salt: int = 0) -> float:
	var h: int = (t.x * 73856093) ^ (t.y * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0


## Vertex/normal/colour/index accumulator for one ArrayMesh surface.
class MeshAcc:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	## Quad from four corners in perimeter order; the winding is chosen so the
	## front face points along n (Godot front faces are clockwise).
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
		var base := verts.size()
		verts.append_array([a, b, c, d])
		for i in 4:
			norms.append(n)
			cols.append(col)
		if (b - a).cross(c - a).dot(n) < 0.0:
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		else:
			idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])

	func empty() -> bool:
		return verts.is_empty()

	func commit(material: Material) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
		return mesh


func build(map: GameMap) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_map = map
	props.clear()
	_prop_xforms.clear()
	_prop_shown.clear()
	_tile_props.clear()
	_occupied.clear()
	var ground_mat := FogView.lit_material({"use_vertex_color": true, "roughness": 0.95})
	add_child(_build_outskirts(map, ground_mat))
	ground = _build_ground(map, ground_mat)
	add_child(ground)
	water = _build_water(map)
	add_child(water)
	_build_props(map)


## Hides (occupied) or restores the props on a building's footprint tiles.
## Footprints are counted, so overlapping footprints restore only when all are gone.
func set_footprint_occupied(tile: Vector2i, footprint: int, occupied: bool) -> void:
	for dy in footprint:
		for dx in footprint:
			var t := tile + Vector2i(dx, dy)
			var was: int = _occupied.get(t, 0)
			var now := was + 1 if occupied else maxi(was - 1, 0)
			if now == 0:
				_occupied.erase(t)
			else:
				_occupied[t] = now
			if (was == 0) != (now == 0):
				_show_tile_props(t, now == 0)


## Number of prop instances currently shown on tile t.
func visible_prop_count(t: Vector2i) -> int:
	var n := 0
	for entry in _tile_props.get(t, []):
		if _prop_shown[entry[0]][entry[1]] != 0:
			n += 1
	return n


func _show_tile_props(t: Vector2i, show: bool) -> void:
	for entry in _tile_props.get(t, []):
		var key: String = entry[0]
		var i: int = entry[1]
		var xf: Transform3D = _prop_xforms[key][i]
		if not show:
			xf = Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin)
		props[key].multimesh.set_instance_transform(i, xf)
		_prop_shown[key][i] = 1 if show else 0


func _is_water(map: GameMap, t: Vector2i) -> bool:
	return map.in_bounds(t) and map.get_terrain(t) == GameMap.WATER


# --- ground -----------------------------------------------------------------------

func _build_ground(map: GameMap, mat: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "Ground"
	var chunks := ceili(map.size / float(CHUNK))
	for cy in chunks:
		for cx in chunks:
			var acc := MeshAcc.new()
			var x0 := cx * CHUNK
			var y0 := cy * CHUNK
			var x1 := mini(x0 + CHUNK, map.size)
			var y1 := mini(y0 + CHUNK, map.size)
			_ground_chunk(map, acc, x0, y0, x1, y1)
			for y in range(y0, y1):
				for x in range(x0, x1):
					if map.get_terrain(Vector2i(x, y)) == GameMap.WATER:
						_banks(map, acc, Vector2i(x, y))
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cy]
			mi.mesh = acc.commit(mat)
			root.add_child(mi)
	return root


## Quarter-tile quads of tiles [x0, x1) x [y0, y1), merging same-colour,
## same-height runs along each row.
func _ground_chunk(map: GameMap, acc: MeshAcc, x0: int, y0: int, x1: int, y1: int) -> void:
	var s := TerrainLogic.SUBS
	var q := TerrainLogic.SUB_SIZE
	var w := (x1 - x0) * s
	for ty in range(y0, y1):
		var row_cols: Array[PackedColorArray] = []
		var row_y := PackedFloat32Array()
		for tx in range(x0, x1):
			var t := Vector2i(tx, ty)
			row_cols.append(TerrainLogic.tile_ground_colors(map, t))
			row_y.append(BED_Y if map.get_terrain(t) == GameMap.WATER else 0.0)
		for ly in s:
			var z := ty + ly * q
			var run_start := 0
			var run_col: Color = row_cols[0][ly * s]
			var run_h: float = row_y[0]
			for i in range(1, w + 1):
				var col := Color()
				var h := 0.0
				if i < w:
					col = row_cols[i / s][ly * s + i % s]
					h = row_y[i / s]
					if col == run_col and h == run_h:
						continue
				var xa := x0 + run_start * q
				var xb := x0 + i * q
				acc.quad(Vector3(xa, run_h, z), Vector3(xb, run_h, z), Vector3(xb, run_h, z + q),
						Vector3(xa, run_h, z + q), Vector3.UP, run_col)
				run_start = i
				run_col = col
				run_h = h


## Stepped voxel banks of water tile t: on each edge facing land (or the map
## edge) an earth face down to a ledge, the ledge, and a face down to the bed;
## plus a ledge corner where only the diagonal neighbour is land.
func _banks(map: GameMap, acc: MeshAcc, t: Vector2i) -> void:
	var o := Vector3(t.x, 0, t.y)
	# Per edge: (neighbour offset, along-edge axis, inward axis, edge origin).
	var edges := [
		[Vector2i(0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), o],
		[Vector2i(0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), o + Vector3(0, 0, 1)],
		[Vector2i(-1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0), o],
		[Vector2i(1, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), o + Vector3(1, 0, 0)],
	]
	for e in edges:
		var d: Vector2i = e[0]
		if _is_water(map, t + d):
			continue
		var u: Vector3 = e[1]
		var inward: Vector3 = e[2]
		var p: Vector3 = e[3]
		# Perpendicular neighbours at the edge's start (u = 0) and end (u = 1).
		var ud := Vector2i(int(u.x), int(u.z))
		var land0 := not _is_water(map, t - ud)
		var land1 := not _is_water(map, t + ud)
		var col: Color = COL_BANK[int(tile_hash(t + d, 301) * 2.0) % 2]
		var up := Vector3.UP
		# Earth face from the ground down to the ledge.
		acc.quad(p, p + u, p + u + up * LEDGE_Y, p + up * LEDGE_Y, inward, col)
		# Ledge top.
		var l := p + up * LEDGE_Y
		acc.quad(l, l + u, l + u + inward * LEDGE_W, l + inward * LEDGE_W, Vector3.UP, TerrainLogic.MUD)
		# Lower face from the ledge to the bed, trimmed where a perpendicular ledge runs.
		var a := LEDGE_W if land0 else 0.0
		var b := 1.0 - LEDGE_W if land1 else 1.0
		var f := l + inward * LEDGE_W
		acc.quad(f + u * a, f + u * b, f + u * b + up * (BED_Y - LEDGE_Y), f + u * a + up * (BED_Y - LEDGE_Y), inward,
				COL_BANK_LOW)
	# Diagonal-only corners.
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			if not (_is_water(map, t + Vector2i(sx, 0)) and _is_water(map, t + Vector2i(0, sz))):
				continue
			if _is_water(map, t + Vector2i(sx, sz)):
				continue
			var cx := o.x + (1.0 if sx > 0 else 0.0)
			var cz := o.z + (1.0 if sz > 0 else 0.0)
			var ix: float = cx - sx * LEDGE_W  # inner x of the corner square
			var iz: float = cz - sz * LEDGE_W
			acc.quad(Vector3(cx, LEDGE_Y, cz), Vector3(ix, LEDGE_Y, cz), Vector3(ix, LEDGE_Y, iz),
					Vector3(cx, LEDGE_Y, iz), Vector3.UP, TerrainLogic.MUD)
			acc.quad(Vector3(ix, LEDGE_Y, cz), Vector3(ix, LEDGE_Y, iz), Vector3(ix, BED_Y, iz), Vector3(ix, BED_Y, cz),
					Vector3(-sx, 0, 0), COL_BANK_LOW)
			acc.quad(Vector3(cx, LEDGE_Y, iz), Vector3(ix, LEDGE_Y, iz), Vector3(ix, BED_Y, iz), Vector3(cx, BED_Y, iz),
					Vector3(0, 0, -sz), COL_BANK_LOW)


# --- outskirts ----------------------------------------------------------------------

## Wasteland ring around the map at ground level, ending in a cliff down to a dark
## lowland plane, so the map edge never shows a void.
func _build_outskirts(map: GameMap, mat: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "Outskirts"
	var acc := MeshAcc.new()
	var n := map.size
	var r := OUTSKIRTS_RING
	# Off-map land is always uncharted (drawn flat by the fog), so whole-tile
	# colours are plenty here; same-colour runs merged along rows.
	for ty in range(-r, n + r):
		var inside_row := ty >= 0 and ty < n
		var tx := -r
		while tx < n + r:
			if inside_row and tx == 0:
				tx = n  # skip the playable map
				continue
			var stop := n + r if not inside_row or tx >= n else 0
			var col := TerrainLogic.outskirts_color(Vector2i(tx, ty))
			var e := tx + 1
			while e < stop and TerrainLogic.outskirts_color(Vector2i(e, ty)) == col:
				e += 1
			acc.quad(Vector3(tx, 0, ty), Vector3(e, 0, ty), Vector3(e, 0, ty + 1), Vector3(tx, 0, ty + 1), Vector3.UP, col)
			tx = e
	# Cliff faces around the ring, one per tile, in rough strata.
	var a := float(-r)
	var b := float(n + r)
	for i in range(-r, n + r):
		var fi := float(i)
		var c0: Color = COL_CLIFF[int(tile_hash(Vector2i(i, -99), 311) * 3.0) % 3]
		var c1: Color = COL_CLIFF[int(tile_hash(Vector2i(i, 99), 311) * 3.0) % 3]
		var c2: Color = COL_CLIFF[int(tile_hash(Vector2i(-99, i), 311) * 3.0) % 3]
		var c3: Color = COL_CLIFF[int(tile_hash(Vector2i(99, i), 311) * 3.0) % 3]
		var dn := -CLIFF_DROP
		acc.quad(Vector3(fi, 0, a), Vector3(fi + 1, 0, a), Vector3(fi + 1, dn, a), Vector3(fi, dn, a), Vector3.FORWARD, c0)
		acc.quad(Vector3(fi, 0, b), Vector3(fi + 1, 0, b), Vector3(fi + 1, dn, b), Vector3(fi, dn, b), Vector3.BACK, c1)
		acc.quad(Vector3(a, 0, fi), Vector3(a, 0, fi + 1), Vector3(a, dn, fi + 1), Vector3(a, dn, fi), Vector3.LEFT, c2)
		acc.quad(Vector3(b, 0, fi), Vector3(b, 0, fi + 1), Vector3(b, dn, fi + 1), Vector3(b, dn, fi), Vector3.RIGHT, c3)
	var mi := MeshInstance3D.new()
	mi.name = "Ring"
	mi.mesh = acc.commit(mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var plane := PlaneMesh.new()
	plane.size = Vector2(n * 6, n * 6)
	plane.material = FogView.lit_material({"albedo_color": COL_LOWLAND, "roughness": 1.0})
	var low := MeshInstance3D.new()
	low.name = "Lowland"
	low.mesh = plane
	low.position = Vector3(n * 0.5, -CLIFF_DROP, n * 0.5)
	low.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(low)
	return root


# --- water / props ---------------------------------------------------------------------

func _multimesh(mesh: Mesh, count: int, node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	return mmi


## Shore distance of the water-surface corner (cx, cy): 0 on a land edge, 1 at >= 2
## tiles from land (distance to the nearest land tile's rectangle; off-map is land).
static func shore_value(map: GameMap, cx: int, cy: int) -> float:
	var best := 2.0
	for ty in range(cy - 2, cy + 2):
		for tx in range(cx - 2, cx + 2):
			if map.in_bounds(Vector2i(tx, ty)) and map.get_terrain(Vector2i(tx, ty)) == GameMap.WATER:
				continue
			var dx := maxf(maxf(tx - cx, cx - (tx + 1)), 0.0)
			var dy := maxf(maxf(ty - cy, cy - (ty + 1)), 0.0)
			best = minf(best, sqrt(dx * dx + dy * dy))
	return best * 0.5


## One merged mesh of every water tile at WATER_Y; vertex colour R = shore distance
## (see shore_value), animated by shaders/water.gdshader.
func _build_water(map: GameMap) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var shore: Dictionary = {}  # corner -> shore value
	for y in map.size:
		for x in map.size:
			if map.get_terrain(Vector2i(x, y)) != GameMap.WATER:
				continue
			var base := verts.size()
			for c in [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x + 1, y + 1), Vector2i(x, y + 1)]:
				if not shore.has(c):
					shore[c] = shore_value(map, c.x, c.y)
				verts.append(Vector3(c.x, WATER_Y, c.y))
				cols.append(Color(shore[c], 0.0, 0.0, 1.0))
				norms.append(Vector3.UP)
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var mmi := MeshInstance3D.new()
	mmi.name = "Water"
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if verts.is_empty():
		return mmi
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(0, WATER_Y - 0.1, 0), Vector3(map.size, 0.2, map.size))
	var mat := ShaderMaterial.new()
	mat.shader = WATER_SHADER
	mesh.surface_set_material(0, mat)
	mmi.mesh = mesh
	mmi.material_override = mat
	return mmi


## One MultiMesh per prop type per PROP_CHUNK x PROP_CHUNK tiles (so off-screen
## props are culled). Tiles already blocked when the map is built (resources,
## starting buildings) get no props.
func _build_props(map: GameMap) -> void:
	var lists: Dictionary = {}  # "type@cx,cy" -> Array[Transform3D]
	var types: Dictionary = {}  # same key -> prop type
	for y in map.size:
		for x in map.size:
			var t := Vector2i(x, y)
			if map.blocked[y * map.size + x] != 0:
				continue
			var entries := []
			for p in TerrainLogic.props_for_tile(map, t):
				var type: String = p.type
				var key := "%s@%d,%d" % [type, x / PROP_CHUNK, y / PROP_CHUNK]
				if not lists.has(key):
					lists[key] = []
					types[key] = type
				var basis := Basis(Vector3.UP, p.rot).scaled(Vector3.ONE * p.scale)
				var off: Vector3 = p.offset
				lists[key].append(Transform3D(basis, Vector3(x + 0.5 + off.x, 0.0, y + 0.5 + off.z)))
				entries.append([key, lists[key].size() - 1])
			if not entries.is_empty():
				_tile_props[t] = entries
	var mat := FogView.lit_material({"use_vertex_color": true, "roughness": 0.9})
	var meshes: Dictionary = {}  # type -> Mesh
	for key in lists:
		var type: String = types[key]
		if not meshes.has(type):
			meshes[type] = VoxelModels.mesh(type)
			meshes[type].surface_set_material(0, mat)
		var xforms: Array = lists[key]
		var mmi := _multimesh(meshes[type], xforms.size(), "Props_" + key.replace("@", "_").replace(",", "_"))
		if not SHADOW_PROPS.has(type):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in xforms.size():
			mmi.multimesh.set_instance_transform(i, xforms[i])
		props[key] = mmi
		_prop_xforms[key] = xforms
		var shown := PackedByteArray()
		shown.resize(xforms.size())
		shown.fill(1)
		_prop_shown[key] = shown
		add_child(mmi)
