class_name TerrainLogic
extends RefCounted
## Pure, deterministic terrain dressing: quarter-tile ground colours and the voxel
## props/ruin pieces placed on each tile. View-only (hashes, no sim RNG); reads the
## GameMap only. Sub-tile ("quarter-tile") coordinates: SUBS per tile along each axis.

const SUBS := 4
const SUB_SIZE := 1.0 / SUBS
const VOXEL := 1.0 / 16.0

## Grass shades from lush (index 0) to sun-dried straw (last).
const GRASS: Array[Color] = [
	Color("#3f6e2a"), Color("#4a7a2e"), Color("#568532"), Color("#638d37"), Color("#73923c"), Color("#879846"),
	Color("#9c9c52"),
]
const DIRT: Array[Color] = [Color("#7d6a4b"), Color("#8a7756"), Color("#6f6045")]
const GRAVEL: Array[Color] = [Color("#8a7d62"), Color("#978a6e"), Color("#a59a80"), Color("#7b705a")]
const PAVING: Array[Color] = [Color("#7f7c73"), Color("#8b887e"), Color("#726f67")]
const PAVING_CRACK := Color("#66645d")
const MOSS: Array[Color] = [Color("#5f7a3c"), Color("#6c8443")]
const BED: Array[Color] = [Color("#5f5a44"), Color("#6a644b"), Color("#56533f")]
const BED_SAND := Color("#8c8160")
const MUD := Color("#5e5238")
## Darker wasteland around the playable map (outskirts ring).
const WASTE: Array[Color] = [Color("#5d5a45"), Color("#67624a"), Color("#545240"), Color("#6a6a48")]

const RUIN_PIECES := ["ruin_wall_a", "ruin_wall_a", "ruin_wall_a", "ruin_wall_b", "ruin_wall_b", "ruin_wall_b",
		"ruin_slab", "ruin_slab", "ruin_slab", "ruin_pillar"]
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


static func _h(t: Vector2i, salt: int) -> float:
	return MapView.tile_hash(t, salt)


## Smooth value noise (0..1) at tile-space point p over a lattice of `cell` tiles.
static func _vnoise(p: Vector2, cell: float, salt: int) -> float:
	var q := p / cell
	var i := Vector2i(floori(q.x), floori(q.y))
	var f := q - Vector2(i)
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	var a := _h(i, salt)
	var b := _h(i + Vector2i(1, 0), salt)
	var c := _h(i + Vector2i(0, 1), salt)
	var d := _h(i + Vector2i(1, 1), salt)
	return lerpf(lerpf(a, b, f.x), lerpf(c, d, f.x), f.y)


## 0 lush .. 1 dry: two octaves of value noise.
static func _dryness(p: Vector2) -> float:
	return 0.65 * _vnoise(p, 11.0, 61) + 0.35 * _vnoise(p, 3.5, 62)


static func _terrain_or(map: GameMap, t: Vector2i, fallback: int) -> int:
	return map.get_terrain(t) if map.in_bounds(t) else fallback


static func _water_adjacent(map: GameMap, t: Vector2i) -> bool:
	for d in DIRS:
		if _terrain_or(map, t + d, GameMap.OPEN) == GameMap.WATER:
			return true
	return false


## Colour of one quarter-tile of ground.
static func ground_color(map: GameMap, sub: Vector2i) -> Color:
	var t := Vector2i(floori(sub.x / float(SUBS)), floori(sub.y / float(SUBS)))
	var local := sub - t * SUBS
	return tile_ground_colors(map, t)[local.y * SUBS + local.x]


## The SUBS x SUBS quarter-tile colours of tile t, row-major (shares the per-tile
## work; ground_color reads one entry of this).
static func tile_ground_colors(map: GameMap, t: Vector2i) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(SUBS * SUBS)
	var kind := map.get_terrain(t)
	# Neighbour terrain across each edge (+x, -x, +z, -z); off-map counts as grass.
	var nb: Array[int] = []
	for d in DIRS:
		nb.append(_terrain_or(map, t + d, GameMap.OPEN))
	# Water tiles within 2 tiles (grass grows lush toward them), and the dryness at
	# the tile corners (bilinear across the quarter-tiles); grass only.
	var waters: Array[Vector2i] = []
	var p := Vector2(t)
	var d00 := 0.0
	var d10 := 0.0
	var d01 := 0.0
	var d11 := 0.0
	var patch := 0.0
	if kind == GameMap.OPEN:
		var n := map.size
		for yy in range(maxi(t.y - 2, 0), mini(t.y + 3, n)):
			for xx in range(maxi(t.x - 2, 0), mini(t.x + 3, n)):
				if map.terrain[yy * n + xx] == GameMap.WATER:
					waters.append(Vector2i(xx, yy))
		d00 = _dryness(p)
		d10 = _dryness(p + Vector2(1, 0))
		d01 = _dryness(p + Vector2(0, 1))
		d11 = _dryness(p + Vector2(1, 1))
		patch = _vnoise(p + Vector2(0.5, 0.5), 6.0, 63)
	for ly in SUBS:
		for lx in SUBS:
			var sub := t * SUBS + Vector2i(lx, ly)
			# Two independent 0..1 values from one hash (same mix as MapView.tile_hash).
			var h: int = (sub.x * 73856093) ^ (sub.y * 19349663) ^ 101
			h = (h ^ (h >> 13)) * 1274126177
			h = h ^ (h >> 16)
			var j := float(h & 0xFFFF) / 65535.0
			var j2 := float((h >> 16) & 0xFFFF) / 65535.0
			# Edge neighbour this quarter-tile borders (first matching edge), or -1.
			var edge := -1
			if lx == SUBS - 1:
				edge = nb[0]
			elif lx == 0:
				edge = nb[1]
			if edge == -1 or edge == kind:
				if ly == SUBS - 1:
					edge = nb[2]
				elif ly == 0:
					edge = nb[3]
			var c: Color
			match kind:
				GameMap.WATER:
					c = BED[int(j * BED.size()) % BED.size()]
					if edge != -1 and edge != GameMap.WATER and j2 < 0.6:
						c = BED_SAND
				GameMap.RUBBLE:
					c = GRAVEL[int(j * GRAVEL.size()) % GRAVEL.size()]
					if j2 > 0.75:
						c = DIRT[int(j * DIRT.size()) % DIRT.size()]
					elif j2 < 0.38:
						c = GRASS[3 + int(j * 3.0) % 3]  # grass pushing through
					elif edge == GameMap.OPEN and j2 < 0.5:
						c = GRASS[4]
				GameMap.RUIN:
					c = PAVING[int(j * PAVING.size()) % PAVING.size()]
					if lx == 0 or ly == 0:
						c = PAVING_CRACK if j2 < 0.5 else c
					if j2 > 0.6:
						c = MOSS[int(j * 2.0) % 2]
				_:
					var fx := (lx + 0.5) * SUB_SIZE
					var fy := (ly + 0.5) * SUB_SIZE
					var dry := lerpf(lerpf(d00, d10, fx), lerpf(d01, d11, fx), fy)
					var idx := dry * 8.0 - 1.0 + (j - 0.5) * 0.9
					if not waters.is_empty():
						var sp := p + Vector2(fx, fy)
						var dmin := 9.0
						for wt in waters:
							var dx := maxf(maxf(wt.x - sp.x, sp.x - wt.x - 1.0), 0.0)
							var dz := maxf(maxf(wt.y - sp.y, sp.y - wt.y - 1.0), 0.0)
							dmin = minf(dmin, sqrt(dx * dx + dz * dz))
						idx -= 4.0 * clampf(1.0 - dmin / 2.0, 0.0, 1.0)
					c = GRASS[clampi(roundi(idx), 0, GRASS.size() - 1)]
					if patch > 0.72 and j2 < (patch - 0.72) * 6.0:
						c = DIRT[int(j * DIRT.size()) % DIRT.size()]  # worn bare patch
					if edge == GameMap.RUBBLE or edge == GameMap.RUIN:
						if j2 < 0.5:
							c = DIRT[int(j * DIRT.size()) % DIRT.size()]
					elif edge == GameMap.WATER and j2 < 0.35:
						c = MUD
			out[ly * SUBS + lx] = c
	return out


## Wasteland colour of an outskirts-ring tile (off the map).
static func outskirts_color(t: Vector2i) -> Color:
	var j := _h(t, 111)
	var n := _vnoise(Vector2(t), 5.0, 112)
	return WASTE[clampi(int(n * 3.0 + j * 1.2), 0, WASTE.size() - 1)]


static func _snap(v: float) -> float:
	return roundf(v / VOXEL) * VOXEL


## Random offset within the tile (snapped to the voxel grid), keeping `margin`
## metres from the tile edges.
static func _offset(t: Vector2i, salt: int, margin: float) -> Vector3:
	var r := 0.5 - margin
	return Vector3(_snap((_h(t, salt) * 2.0 - 1.0) * r), 0.0, _snap((_h(t, salt + 1) * 2.0 - 1.0) * r))


static func _quarter_turn(t: Vector2i, salt: int) -> float:
	return float(int(_h(t, salt) * 4.0) % 4) * PI * 0.5


static func _prop(type: String, offset: Vector3, rot: float, scale: float) -> Dictionary:
	return {"type": type, "offset": offset, "rot": rot, "scale": scale}


## Props on tile t: [{type, offset (from the tile centre, y = 0), rot (radians
## about +Y), scale}]. Deterministic; empty for water.
static func props_for_tile(map: GameMap, t: Vector2i) -> Array:
	var out := []
	match map.get_terrain(t):
		GameMap.RUIN:
			var piece: String = RUIN_PIECES[int(_h(t, 201) * RUIN_PIECES.size()) % RUIN_PIECES.size()]
			var scale := 1.0
			var offset := Vector3.ZERO
			if piece == "ruin_pillar":
				scale = 1.0 + 0.3 * _h(t, 202)  # tall broken columns, up to ~1.9 m
				offset = _offset(t, 203, 0.42)
			var rot := _quarter_turn(t, 205)
			if piece == "ruin_wall_a":
				# A thin wall: slide it across its thickness so walls don't line up on the grid.
				offset = Vector3(0, 0, _snap((_h(t, 204) - 0.5) * 0.5)).rotated(Vector3.UP, rot)
				offset = Vector3(_snap(offset.x), 0.0, _snap(offset.z))
			out.append(_prop(piece, offset, rot, scale))
			if _h(t, 206) < 0.7:
				out.append(_prop("grass_tuft" if _h(t, 207) < 0.7 else "flowers", _offset(t, 208, 0.12),
						_quarter_turn(t, 210), 1.0))
		GameMap.RUBBLE:
			var n := 1 + int(_h(t, 221) * 3.0) % 3
			for i in n:
				var s := 230 + i * 5
				out.append(_prop("debris" if _h(t, s) < 0.55 else "pebbles", _offset(t, s + 1, 0.25),
						_quarter_turn(t, s + 3), 1.0))
			if _h(t, 228) < 0.3:
				out.append(_prop("grass_tuft", _offset(t, 226, 0.15), _quarter_turn(t, 229), 1.0))
		GameMap.OPEN:
			if _water_adjacent(map, t) and _h(t, 241) < 0.6:
				var n := 1 + int(_h(t, 242) * 2.0) % 2
				for i in n:
					var s := 250 + i * 5
					var off := _offset(t, s, 0.2)
					# Pull the reeds toward the water's edge.
					for d in DIRS:
						if _terrain_or(map, t + d, GameMap.OPEN) == GameMap.WATER:
							off += Vector3(d.x, 0, d.y) * 0.2
							break
					off = Vector3(_snap(clampf(off.x, -0.32, 0.32)), 0.0, _snap(clampf(off.z, -0.32, 0.32)))
					out.append(_prop("reeds", off, _quarter_turn(t, s + 2), 1.0))
			if _h(t, 261) < 0.35:
				var n := 1 + int(_h(t, 262) * 3.0) % 3
				for i in n:
					var s := 270 + i * 5
					out.append(_prop("flowers" if _h(t, s) < 0.3 else "grass_tuft", _offset(t, s + 1, 0.2),
							_quarter_turn(t, s + 3), 1.0))
	return out
