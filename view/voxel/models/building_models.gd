class_name BuildingModels
extends RefCounted
## Code-authored voxel buildings and enclaves, plus the construction-site frame.
## Grid: x right, y up, z index 0 = north (-Z). The RTS camera looks north, so
## the high-z (south, +Z) side faces the viewer: doors, signs and details go there
## and tall parts sit towards the back. Each grid fits its footprint (16 voxels per
## tile) with a one-voxel margin so neighbours don't fuse; walls fill the whole tile
## so a run of them tiles seamlessly. Roofs, banners and trim carry the team colour.
## The drawing helpers below are shared with NatureModels.

const TYPES := ["hub", "shelter", "farm", "scrapyard", "fuel_depot", "barracks", "watchtower", "wall",
		"workshop", "rail_clan", "signal_keepers", "dam_wardens", "bone_riders", "foundry_children", "site"]


static func build(type: String) -> VoxelGrid:
	match type:
		"hub":
			return _hub()
		"shelter":
			return _shelter()
		"farm":
			return _farm()
		"scrapyard":
			return _scrapyard()
		"fuel_depot":
			return _fuel_depot()
		"barracks":
			return _barracks()
		"watchtower":
			return _watchtower()
		"wall":
			return _wall()
		"workshop":
			return _workshop()
		"rail_clan":
			return _rail_clan()
		"signal_keepers":
			return _signal_keepers()
		"dam_wardens":
			return _dam_wardens()
		"bone_riders":
			return _bone_riders()
		"foundry_children":
			return _foundry_children()
		"site":
			return _site()
	return null


# --- shared drawing helpers -------------------------------------------------

## Inclusive box fill.
static func box(g: VoxelGrid, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, c: Color) -> void:
	g.fill(Vector3i(x0, y0, z0), Vector3i(x1, y1, z1), c)


static func dot(g: VoxelGrid, x: int, y: int, z: int, c: Color) -> void:
	g.set_v(Vector3i(x, y, z), c)


static func clear(g: VoxelGrid, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int) -> void:
	g.clear(Vector3i(x0, y0, z0), Vector3i(x1, y1, z1))


## Deterministic 0..99 hash of a cell (wear, rubble, crop variation).
static func hash100(x: int, y: int, z: int, salt: int = 0) -> int:
	var h := x * 374761393 + y * 668265263 + z * 1442695041 + salt * 1274126177
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return absi(h) % 100


## Replaces `pct`% of the cells holding `base` with `alt` (weathering, brick mix).
static func grit(g: VoxelGrid, base: Color, alt: Color, pct: int, salt: int = 0) -> void:
	var cells: Array = g._cells  # flat z-major layout, see VoxelGrid._idx
	var i := 0
	for z in g.size.z:
		for y in g.size.y:
			for x in g.size.x:
				var c: Variant = cells[i]
				if c != null and c == base and hash100(x, y, z, salt) < pct:
					cells[i] = alt
				i += 1


## Vertical cylinder (axis y) centred on (cx, cz) in voxel units, radius r.
static func cyl(g: VoxelGrid, cx: float, cz: float, r: float, y0: int, y1: int, c: Color) -> void:
	cone(g, cx, cz, r, r, y0, y1, c)


## Vertical frustum: radius r0 at y0 shrinking (or growing) linearly to r1 at y1.
static func cone(g: VoxelGrid, cx: float, cz: float, r0: float, r1: float, y0: int, y1: int, c: Color) -> void:
	for y in range(y0, y1 + 1):
		var t := 0.0 if y1 == y0 else float(y - y0) / float(y1 - y0)
		var r := lerpf(r0, r1, t)
		for z in range(floori(cz - r), ceili(cz + r) + 1):
			for x in range(floori(cx - r), ceili(cx + r) + 1):
				var dx := x + 0.5 - cx
				var dz := z + 0.5 - cz
				if dx * dx + dz * dz <= r * r:
					dot(g, x, y, z, c)


## Disc (or ring when r_in > 0) in the x-y plane at depth z.
static func disc_z(g: VoxelGrid, cx: float, cy: float, z: int, r: float, c: Color, r_in: float = -1.0) -> void:
	for y in range(floori(cy - r), ceili(cy + r) + 1):
		for x in range(floori(cx - r), ceili(cx + r) + 1):
			var d2 := (x + 0.5 - cx) * (x + 0.5 - cx) + (y + 0.5 - cy) * (y + 0.5 - cy)
			if d2 <= r * r and d2 > r_in * r_in * signf(r_in):
				dot(g, x, y, z, c)


## Disc (or ring) in the y-z plane at x.
static func disc_x(g: VoxelGrid, x: int, cy: float, cz: float, r: float, c: Color, r_in: float = -1.0) -> void:
	for z in range(floori(cz - r), ceili(cz + r) + 1):
		for y in range(floori(cy - r), ceili(cy + r) + 1):
			var d2 := (z + 0.5 - cz) * (z + 0.5 - cz) + (y + 0.5 - cy) * (y + 0.5 - cy)
			if d2 <= r * r and d2 > r_in * r_in * signf(r_in):
				dot(g, x, y, z, c)


## Stepped gable roof with its ridge along x: layer k (at y0 + k) spans
## z0 + k*step .. z1 - k*step. Corrugation ribs alternate a/b per x column.
## Returns the top layer's y.
static func gable_x(g: VoxelGrid, x0: int, x1: int, z0: int, z1: int, y0: int, step: int, a: Color, b: Color) -> int:
	var k := 0
	while z0 + k * step <= z1 - k * step:
		for x in range(x0, x1 + 1):
			box(g, x, y0 + k, z0 + k * step, x, y0 + k, z1 - k * step, a if x % 2 == 0 else b)
		k += 1
	return y0 + k - 1


## Stepped gable roof with its ridge along z (gable end faces the camera).
static func gable_z(g: VoxelGrid, x0: int, x1: int, z0: int, z1: int, y0: int, step: int, a: Color, b: Color) -> int:
	var k := 0
	while x0 + k * step <= x1 - k * step:
		for z in range(z0, z1 + 1):
			box(g, x0 + k * step, y0 + k, z, x1 - k * step, y0 + k, z, a if z % 2 == 0 else b)
		k += 1
	return y0 + k - 1


## 4x4 barrel with the corners cut and a darker hoop band.
static func barrel(g: VoxelGrid, x0: int, y0: int, z0: int, h: int, c: Color) -> void:
	box(g, x0 + 1, y0, z0, x0 + 2, y0 + h - 1, z0 + 3, c)
	box(g, x0, y0, z0 + 1, x0 + 3, y0 + h - 1, z0 + 2, c)
	var band := c.darkened(0.3)
	var m := y0 + h / 2
	box(g, x0 + 1, m, z0, x0 + 2, m, z0 + 3, band)
	box(g, x0, m, z0 + 1, x0 + 3, m, z0 + 2, band)
	box(g, x0 + 1, y0 + h - 1, z0 + 1, x0 + 2, y0 + h - 1, z0 + 2, c.darkened(0.45))


## Wooden crate: dark edges, lighter plank faces.
static func crate(g: VoxelGrid, x0: int, y0: int, z0: int, s: int) -> void:
	var e := s - 1
	box(g, x0, y0, z0, x0 + e, y0 + e, z0 + e, Palette.WOOD_DARK)
	if s < 3:
		return
	box(g, x0 + 1, y0 + 1, z0, x0 + e - 1, y0 + e - 1, z0 + e, Palette.WOOD)
	box(g, x0, y0 + 1, z0 + 1, x0 + e, y0 + e - 1, z0 + e - 1, Palette.WOOD)
	box(g, x0 + 1, y0, z0 + 1, x0 + e - 1, y0 + e, z0 + e - 1, Palette.WOOD)


## Hanging banner on a south face at depth z: team cloth with a darker centre
## stripe, a swallowtail notch and a dark rod across the top.
static func banner(g: VoxelGrid, x0: int, x1: int, y_bot: int, y_top: int, z: int) -> void:
	box(g, x0, y_bot, z, x1, y_top, z, Palette.team(1.0))
	var mid := (x0 + x1) / 2
	box(g, mid, y_bot + 1, z, mid + (1 - (x1 - x0) % 2), y_top - 2, z, Palette.team(0.6))
	clear(g, mid, y_bot, z, mid + (1 - (x1 - x0) % 2), y_bot, z)
	box(g, x0 - 1, y_top + 1, z, x1 + 1, y_top + 1, z, Palette.METAL_DARK)


## Merlons (2 on, 2 off) along the outer rim of a rectangle at height y.
static func crenels(g: VoxelGrid, x0: int, z0: int, x1: int, z1: int, y: int, h: int, c: Color) -> void:
	for x in range(x0, x1 + 1):
		if (x - x0) % 4 < 2:
			box(g, x, y, z0, x, y + h - 1, z0, c)
			box(g, x, y, z1, x, y + h - 1, z1, c)
	for z in range(z0, z1 + 1):
		if (z - z0) % 4 < 2:
			box(g, x0, y, z, x0, y + h - 1, z, c)
			box(g, x1, y, z, x1, y + h - 1, z, c)


## Lumpy junk mound centred on (cx, cz): height falls off with distance.
static func heap(g: VoxelGrid, cx: float, cz: float, r: float, h: float, y0: int, cols: Array, salt: int) -> void:
	for z in range(floori(cz - r), ceili(cz + r) + 1):
		for x in range(floori(cx - r), ceili(cx + r) + 1):
			var d := Vector2(x + 0.5 - cx, z + 0.5 - cz).length()
			if d > r:
				continue
			var top := y0 + int(h * (1.0 - d / r) + float(hash100(x, 0, z, salt) % 3) - 0.5)
			for y in range(y0, top + 1):
				dot(g, x, y, z, cols[hash100(x, y, z, salt + 1) % cols.size()])


# --- player buildings -------------------------------------------------------

## Fortified concrete keep: curtain wall with a team band, round corner towers
## with team cones, a gatehouse facing the camera, banners and a roof antenna.
static func _hub() -> VoxelGrid:
	var g := VoxelGrid.new(46, 48, 46)
	box(g, 1, 0, 1, 44, 1, 44, Palette.CONCRETE_DARK)
	# curtain wall with a painted team band and merlons
	box(g, 4, 2, 4, 41, 11, 41, Palette.CONCRETE)
	box(g, 4, 7, 4, 41, 9, 41, Palette.team(0.8))
	clear(g, 7, 2, 7, 38, 11, 38)
	box(g, 4, 11, 4, 41, 11, 41, Palette.CONCRETE_DARK)
	clear(g, 7, 11, 7, 38, 11, 38)
	crenels(g, 4, 4, 41, 41, 12, 2, Palette.CONCRETE)
	# corner towers: round, banded, team cone roofs with a finial
	for c in [Vector2(5.5, 5.5), Vector2(40.5, 5.5), Vector2(5.5, 40.5), Vector2(40.5, 40.5)]:
		cyl(g, c.x, c.y, 4.8, 2, 17, Palette.CONCRETE)
		cyl(g, c.x, c.y, 4.8, 7, 9, Palette.team(0.8))
		cyl(g, c.x, c.y, 5.4, 18, 19, Palette.CONCRETE_DARK)
		cone(g, c.x, c.y, 5.4, 1.0, 20, 27, Palette.team(1.0))
		cyl(g, c.x, c.y, 5.4, 20, 20, Palette.team(0.7))
		box(g, int(c.x), 28, int(c.y), int(c.x), 29, int(c.y), Palette.METAL_DARK)
	# central keep
	box(g, 13, 2, 10, 32, 30, 31, Palette.CONCRETE)
	box(g, 13, 2, 10, 32, 4, 31, Palette.CONCRETE_DARK)
	box(g, 13, 26, 10, 32, 27, 31, Palette.team(0.8))
	box(g, 13, 31, 10, 32, 31, 31, Palette.team(0.9))
	box(g, 13, 32, 10, 32, 33, 31, Palette.CONCRETE)
	clear(g, 14, 32, 11, 31, 33, 30)
	crenels(g, 13, 10, 32, 31, 34, 1, Palette.CONCRETE)
	# arrow slits on the keep, and a lit window band facing south
	for x in [20, 25]:
		box(g, x, 13, 31, x, 16, 31, Palette.METAL_DARK)
	for z in [14, 20, 26]:
		box(g, 13, 13, z, 13, 16, z, Palette.METAL_DARK)
		box(g, 32, 13, z, 32, 16, z, Palette.METAL_DARK)
		box(g, 13, 20, z, 13, 22, z, Palette.METAL_DARK)
		box(g, 32, 20, z, 32, 22, z, Palette.METAL_DARK)
	box(g, 20, 19, 31, 25, 22, 31, Palette.GLASS)
	box(g, 20, 23, 31, 25, 23, 31, Palette.CONCRETE_DARK)
	# big team banners hanging down the keep front
	banner(g, 14, 17, 12, 28, 32)
	banner(g, 28, 31, 12, 28, 32)
	# gatehouse on the south wall, metal gate with rust bars, team crest
	box(g, 16, 2, 36, 29, 16, 43, Palette.CONCRETE)
	box(g, 16, 7, 36, 29, 9, 43, Palette.team(0.8))
	box(g, 16, 2, 36, 29, 3, 43, Palette.CONCRETE_DARK)
	clear(g, 19, 2, 36, 26, 10, 43)
	box(g, 19, 2, 40, 26, 10, 40, Palette.METAL_DARK)
	box(g, 19, 4, 41, 26, 4, 41, Palette.RUST)
	box(g, 19, 8, 41, 26, 8, 41, Palette.RUST)
	box(g, 22, 2, 41, 23, 10, 41, Palette.RUST_DARK)
	box(g, 18, 11, 43, 27, 11, 43, Palette.CONCRETE_DARK)
	crenels(g, 16, 36, 29, 43, 17, 2, Palette.CONCRETE)
	box(g, 20, 12, 44, 25, 15, 44, Palette.team(1.0))
	box(g, 22, 13, 44, 23, 14, 44, Palette.GOLD)
	dot(g, 17, 11, 44, Palette.EMBER)
	dot(g, 28, 11, 44, Palette.EMBER)
	# roof: stair hut with a team roof and flag, radio antenna with a dish
	box(g, 15, 32, 12, 20, 36, 17, Palette.CONCRETE_DARK)
	box(g, 14, 37, 11, 21, 37, 18, Palette.team(0.75))
	box(g, 17, 38, 14, 17, 46, 14, Palette.METAL_DARK)
	box(g, 18, 42, 14, 23, 45, 14, Palette.team(1.0))
	box(g, 18, 43, 14, 23, 43, 14, Palette.team(0.65))
	box(g, 28, 32, 15, 28, 45, 15, Palette.METAL)
	box(g, 26, 39, 15, 30, 39, 15, Palette.METAL)
	box(g, 27, 42, 15, 29, 42, 15, Palette.METAL)
	dot(g, 28, 46, 15, Palette.EMBER)
	box(g, 29, 35, 15, 30, 37, 16, Palette.BONE)
	# courtyard clutter: crates, a barrel, sandbags
	crate(g, 33, 2, 33, 3)
	crate(g, 33, 5, 33, 3)
	crate(g, 36, 2, 34, 3)
	barrel(g, 30, 2, 33, 5, Palette.RUST)
	for x in range(8, 13):
		box(g, x, 2, 33, x, 3, 36, Palette.CANVAS if x % 2 == 0 else Palette.HIDE)
	grit(g, Palette.CONCRETE, Palette.CONCRETE_DARK, 7, 1)
	grit(g, Palette.CONCRETE, Palette.STONE, 6, 2)
	return g


## Corrugated-roof hut: plank walls patched with rusty sheet, a team awning
## over the door, a stove pipe and a rain barrel.
static func _shelter() -> VoxelGrid:
	var g := VoxelGrid.new(30, 22, 30)
	box(g, 3, 0, 5, 26, 0, 24, Palette.CONCRETE_DARK)
	for x in range(4, 26):
		box(g, x, 1, 6, x, 9, 23, Palette.WOOD if (x / 2) % 2 == 0 else Palette.WOOD_DARK)
	for z in range(6, 24):
		var c := Palette.WOOD if (z / 2) % 2 == 0 else Palette.WOOD_DARK
		box(g, 4, 1, z, 4, 9, z, c)
		box(g, 25, 1, z, 25, 9, z, c)
	# rusty sheet patch on the east wall
	for z in range(10, 18):
		box(g, 25, 2, z, 25, 7, z, Palette.RUST if z % 2 == 0 else Palette.RUST_DARK)
	# recessed door, windows
	clear(g, 13, 1, 23, 16, 7, 23)
	box(g, 13, 1, 22, 16, 7, 22, Palette.WOOD_DARK)
	box(g, 7, 4, 23, 9, 6, 23, Palette.GLASS)
	box(g, 20, 4, 23, 22, 6, 23, Palette.GLASS)
	box(g, 6, 3, 24, 10, 3, 24, Palette.WOOD_DARK)
	box(g, 19, 3, 24, 23, 3, 24, Palette.WOOD_DARK)
	# team corrugated gable roof with a dark ridge cap
	var top := gable_x(g, 2, 27, 4, 25, 10, 2, Palette.team(1.0), Palette.team(0.8))
	box(g, 2, top, 14, 27, top, 15, Palette.team(0.55))
	# stove pipe
	box(g, 21, 12, 9, 22, 19, 10, Palette.METAL)
	box(g, 20, 20, 8, 23, 20, 11, Palette.METAL_DARK)
	# awning on posts over the door
	box(g, 11, 8, 24, 18, 8, 27, Palette.team(0.7))
	box(g, 11, 1, 27, 11, 7, 27, Palette.WOOD_DARK)
	box(g, 18, 1, 27, 18, 7, 27, Palette.WOOD_DARK)
	barrel(g, 26, 1, 19, 6, Palette.RUST)
	crate(g, 0, 1, 24, 3)
	crate(g, 1, 4, 25, 2)
	return g


## Soil rows of wheat and cabbages inside a team-painted fence, with a scarecrow.
static func _farm() -> VoxelGrid:
	var g := VoxelGrid.new(30, 13, 30)
	box(g, 1, 0, 1, 28, 0, 28, Palette.SOIL.darkened(0.25))
	for r in [3, 7, 11, 15, 19, 23]:
		box(g, 3, 1, r, 13, 1, r + 1, Palette.SOIL)
		box(g, 16, 1, r, 26, 1, r + 1, Palette.SOIL)
		# wheat: stalks with golden heads, varied height
		for x in range(3, 14):
			for z in [r, r + 1]:
				if hash100(x, 0, z, 5) < 70:
					var h := 3 + hash100(x, 1, z, 5) % 2
					box(g, x, 2, z, x, h, z, Palette.CROP)
					box(g, x, h + 1, z, x, h + 2, z, Palette.GOLD)
		# cabbages
		for x in range(16, 26, 3):
			box(g, x, 2, r, x + 1, 3, r + 1, Palette.LEAF)
			dot(g, x + hash100(x, 2, r, 6) % 2, 4, r + hash100(x, 3, r, 6) % 2, Palette.LEAF_DARK)
			dot(g, x - 1 + 3 * (hash100(x, 4, r, 6) % 2), 2, r, Palette.LEAF_DARK)
	# fence: team posts and rails, a gate gap on the south side
	for i in range(1, 29, 3):
		for p in [Vector2i(i, 1), Vector2i(i, 28), Vector2i(1, i), Vector2i(28, i)]:
			box(g, p.x, 1, p.y, p.x, 6, p.y, Palette.team(1.0))
	for y in [3, 5]:
		box(g, 1, y, 1, 28, y, 1, Palette.team(0.7))
		box(g, 1, y, 28, 28, y, 28, Palette.team(0.7))
		box(g, 1, y, 1, 1, y, 28, Palette.team(0.7))
		box(g, 28, y, 1, 28, y, 28, Palette.team(0.7))
	box(g, 1, 1, 28, 28, 1, 28, Palette.team(0.85))
	clear(g, 12, 1, 28, 17, 6, 28)
	box(g, 12, 1, 28, 12, 7, 28, Palette.team(1.0))
	box(g, 17, 1, 28, 17, 7, 28, Palette.team(1.0))
	# scarecrow on the path between the fields, wearing team colours
	box(g, 14, 1, 13, 15, 9, 13, Palette.WOOD)
	box(g, 11, 7, 13, 18, 7, 13, Palette.WOOD)
	box(g, 13, 4, 12, 16, 8, 14, Palette.team(1.0))
	box(g, 11, 6, 13, 12, 7, 13, Palette.team(0.8))
	box(g, 17, 6, 13, 18, 7, 13, Palette.team(0.8))
	box(g, 13, 9, 12, 16, 11, 14, Palette.CANVAS)
	box(g, 12, 11, 11, 17, 11, 15, Palette.WOOD_DARK)
	box(g, 14, 12, 12, 15, 12, 14, Palette.WOOD_DARK)
	return g


## Scrapyard: team shed, a rust heap, a wrecked car and a crane whose team jib
## swings out over the heap with a magnet.
static func _scrapyard() -> VoxelGrid:
	var g := VoxelGrid.new(30, 26, 30)
	box(g, 1, 0, 1, 28, 0, 28, Palette.CONCRETE_DARK)
	grit(g, Palette.CONCRETE_DARK, Palette.ASPHALT, 25, 3)
	# open-fronted shed with team panel walls and a sloped team roof
	box(g, 2, 1, 2, 13, 10, 12, Palette.team(0.7))
	for x in [2, 13]:
		box(g, x, 1, 2, x, 10, 2, Palette.METAL)
		box(g, x, 1, 12, x, 10, 12, Palette.METAL)
	clear(g, 4, 1, 9, 11, 8, 12)
	box(g, 4, 1, 9, 11, 1, 11, Palette.METAL_DARK)
	box(g, 5, 2, 9, 9, 3, 9, Palette.WOOD)
	for z in range(1, 15):
		var yr := 11 + (14 - z) / 4
		for x in range(1, 15):
			box(g, x, 11, z, x, yr, z, Palette.team(1.0) if x % 2 == 0 else Palette.team(0.8))
	# rust heap with a pipe and a tyre sticking out
	heap(g, 17.0, 20.0, 9.0, 8.0, 1,
			[Palette.RUST, Palette.RUST_DARK, Palette.METAL, Palette.RUST, Palette.COPPER, Palette.METAL_DARK], 11)
	g.line(Vector3i(14, 5, 17), Vector3i(10, 10, 21), Palette.METAL)
	disc_z(g, 21.5, 6.5, 28, 2.6, Palette.ASPHALT, 1.2)
	# wrecked car on the west side
	box(g, 2, 2, 16, 7, 3, 26, Palette.RUST)
	box(g, 2, 4, 18, 7, 6, 23, Palette.RUST_DARK)
	box(g, 3, 5, 23, 6, 6, 23, Palette.GLASS.darkened(0.3))
	box(g, 2, 7, 19, 7, 7, 22, Palette.RUST)
	for z in [17, 24]:
		box(g, 1, 1, z, 1, 2, z + 1, Palette.ASPHALT)
		box(g, 8, 1, z, 8, 2, z + 1, Palette.ASPHALT)
	# crane: concrete base, team lattice mast, cab, jib along z, counterweight
	box(g, 23, 1, 1, 28, 3, 6, Palette.CONCRETE)
	for y in range(4, 22):
		var c := Palette.team(0.9) if y % 3 != 0 else Palette.METAL_DARK
		box(g, 25, y, 3, 26, y, 4, c)
	box(g, 23, 16, 1, 28, 19, 6, Palette.team(1.0))
	box(g, 24, 17, 6, 27, 18, 6, Palette.GLASS)
	box(g, 25, 22, 0, 26, 23, 24, Palette.team(0.85))
	for z in range(7, 25, 3):
		dot(g, 25, 22, z, Palette.METAL_DARK)
		dot(g, 26, 22, z, Palette.METAL_DARK)
	box(g, 24, 20, 0, 27, 21, 2, Palette.CONCRETE)
	box(g, 25, 14, 22, 25, 21, 22, Palette.METAL_DARK)
	box(g, 24, 12, 20, 27, 13, 24, Palette.METAL_DARK)
	return g


## Fuel depot: a big team tank with a ladder, a second tank, pipes to a pump
## house, barrels and hazard striping.
static func _fuel_depot() -> VoxelGrid:
	var g := VoxelGrid.new(30, 24, 30)
	box(g, 1, 0, 1, 28, 0, 28, Palette.CONCRETE)
	for i in range(1, 29):
		var c := Palette.GOLD if (i / 2) % 2 == 0 else Palette.METAL_DARK
		dot(g, i, 0, 28, c)
		dot(g, 1, 0, i, c)
	grit(g, Palette.CONCRETE, Palette.CONCRETE_DARK, 12, 4)
	# big tank
	cyl(g, 11.0, 11.0, 8.2, 1, 1, Palette.CONCRETE_DARK)
	cyl(g, 11.0, 11.0, 7.5, 2, 18, Palette.team(1.0))
	cyl(g, 11.0, 11.0, 7.6, 7, 7, Palette.team(0.7))
	cyl(g, 11.0, 11.0, 7.6, 13, 13, Palette.team(0.7))
	cyl(g, 11.0, 11.0, 6.5, 19, 19, Palette.team(0.85))
	cyl(g, 11.0, 11.0, 4.5, 20, 20, Palette.team(0.85))
	cyl(g, 11.0, 11.0, 1.6, 21, 21, Palette.METAL)
	box(g, 9, 2, 19, 9, 19, 19, Palette.METAL_DARK)
	box(g, 12, 2, 19, 12, 19, 19, Palette.METAL_DARK)
	for y in range(3, 19, 2):
		box(g, 10, y, 19, 11, y, 19, Palette.METAL)
	box(g, 5, 9, 16, 7, 11, 17, Palette.GOLD)
	# small tank
	cyl(g, 23.5, 7.5, 4.5, 1, 13, Palette.team(0.9))
	cyl(g, 23.5, 7.5, 4.6, 7, 7, Palette.METAL)
	cyl(g, 23.5, 7.5, 3.5, 14, 14, Palette.team(0.7))
	# pipes (with copper joints) to the pump house
	box(g, 18, 4, 10, 21, 5, 11, Palette.METAL)
	box(g, 20, 4, 10, 21, 5, 19, Palette.METAL)
	box(g, 23, 4, 12, 24, 5, 19, Palette.METAL)
	box(g, 20, 4, 10, 21, 5, 11, Palette.COPPER)
	box(g, 23, 4, 12, 24, 5, 13, Palette.COPPER)
	box(g, 19, 1, 19, 26, 7, 26, Palette.METAL_DARK)
	box(g, 18, 8, 18, 27, 8, 27, Palette.team(0.8))
	disc_z(g, 22.5, 4.5, 27, 2.5, Palette.RUST, 1.2)
	dot(g, 22, 4, 27, Palette.RUST)
	g.line(Vector3i(19, 3, 27), Vector3i(15, 1, 28), Palette.ASPHALT)
	# barrels
	barrel(g, 2, 1, 21, 6, Palette.RUST)
	barrel(g, 6, 1, 22, 6, Palette.team(0.85))
	barrel(g, 3, 1, 25, 6, Palette.COPPER)
	barrel(g, 3, 7, 22, 5, Palette.RUST_DARK)
	return g


## Long team-roofed hall with double doors, a sandbagged training yard, dummies,
## a weapon rack and a tall team flag.
static func _barracks() -> VoxelGrid:
	var g := VoxelGrid.new(46, 36, 46)
	box(g, 2, 0, 2, 43, 0, 43, Palette.CONCRETE_DARK)
	grit(g, Palette.CONCRETE_DARK, Palette.SOIL, 20, 7)
	box(g, 4, 1, 6, 41, 13, 24, Palette.CONCRETE)
	box(g, 4, 1, 6, 41, 3, 24, Palette.CONCRETE_DARK)
	box(g, 4, 11, 6, 41, 13, 24, Palette.team(0.75))
	for x in [4, 10, 21, 24, 35, 41]:
		box(g, x, 1, 25, x, 13, 25, Palette.CONCRETE_DARK)
	for x0 in [12, 30]:
		clear(g, x0, 1, 24, x0 + 3, 8, 24)
		box(g, x0, 1, 23, x0 + 3, 8, 23, Palette.WOOD_DARK)
		box(g, x0 + 1, 1, 23, x0 + 2, 8, 23, Palette.WOOD)
		box(g, x0 - 1, 9, 25, x0 + 4, 9, 25, Palette.team(1.0))
	for x in [6, 17, 26, 37]:
		box(g, x, 6, 24, x + 1, 8, 24, Palette.GLASS)
	var top := gable_x(g, 2, 43, 4, 26, 14, 2, Palette.team(1.0), Palette.team(0.82))
	box(g, 6, top + 1, 15, 39, top + 1, 15, Palette.METAL_DARK)
	for x in [10, 22, 34]:
		box(g, x, top + 1, 14, x + 1, top + 2, 16, Palette.METAL)
	# sandbag walls around the yard (offset courses), an entrance gap
	for y in range(1, 4):
		for x in range(4, 42):
			var c := Palette.CANVAS if ((x + y * 2) / 3) % 2 == 0 else Palette.HIDE
			box(g, x, y, 42, x, y, 43, c)
		for z in range(30, 44):
			var c := Palette.CANVAS if ((z + y * 2) / 3) % 2 == 0 else Palette.HIDE
			box(g, 4, y, z, 5, y, z, c)
			box(g, 40, y, z, 41, y, z, c)
	clear(g, 20, 1, 42, 25, 3, 43)
	# flag pole with a big team flag
	box(g, 7, 1, 34, 9, 2, 36, Palette.CONCRETE)
	box(g, 8, 3, 35, 8, 33, 35, Palette.METAL)
	dot(g, 8, 34, 35, Palette.GOLD)
	box(g, 9, 26, 35, 17, 32, 35, Palette.team(1.0))
	box(g, 9, 29, 35, 17, 29, 35, Palette.team(0.6))
	clear(g, 17, 28, 35, 17, 30, 35)
	# training dummies
	for x in [22, 30]:
		box(g, x, 1, 34, x, 9, 34, Palette.WOOD)
		box(g, x - 1, 4, 33, x + 1, 8, 35, Palette.CANVAS)
		box(g, x - 2, 7, 34, x + 2, 7, 34, Palette.WOOD)
		box(g, x, 9, 34, x, 10, 34, Palette.CANVAS.darkened(0.2))
	# weapon rack
	box(g, 34, 1, 36, 38, 1, 37, Palette.WOOD_DARK)
	box(g, 34, 5, 36, 38, 5, 37, Palette.WOOD_DARK)
	for x in [34, 36, 38]:
		box(g, x, 2, 36, x, 7, 36, Palette.WOOD)
		dot(g, x, 8, 36, Palette.METAL)
	grit(g, Palette.CONCRETE, Palette.CONCRETE_DARK, 8, 8)
	return g


## Wood stilts with dark metal X-bracing, a team platform and lookout with a
## stepped team roof, a searchlight and a pennant.
static func _watchtower() -> VoxelGrid:
	var g := VoxelGrid.new(14, 57, 14)
	var legs := [Vector2i(1, 1), Vector2i(11, 1), Vector2i(1, 11), Vector2i(11, 11)]
	for l in legs:
		box(g, l.x - 1, 0, l.y - 1, l.x + 2, 1, l.y + 2, Palette.CONCRETE_DARK)
		box(g, l.x, 2, l.y, l.x + 1, 36, l.y + 1, Palette.WOOD)
	for y0 in [2, 14, 26]:
		var y1: int = y0 + 10
		for z in [1, 12]:
			g.line(Vector3i(2, y0, z), Vector3i(11, y1, z), Palette.METAL_DARK)
			g.line(Vector3i(11, y0, z), Vector3i(2, y1, z), Palette.METAL_DARK)
		for x in [1, 12]:
			g.line(Vector3i(x, y0, 2), Vector3i(x, y1, 11), Palette.METAL_DARK)
			g.line(Vector3i(x, y0, 11), Vector3i(x, y1, 2), Palette.METAL_DARK)
		box(g, 1, y1 + 1, 1, 12, y1 + 1, 1, Palette.WOOD_DARK)
		box(g, 1, y1 + 1, 12, 12, y1 + 1, 12, Palette.WOOD_DARK)
		box(g, 1, y1 + 1, 1, 1, y1 + 1, 12, Palette.WOOD_DARK)
		box(g, 12, y1 + 1, 1, 12, y1 + 1, 12, Palette.WOOD_DARK)
	# platform, parapet, corner posts
	box(g, 0, 37, 0, 13, 38, 13, Palette.team(0.7))
	box(g, 0, 39, 0, 13, 41, 13, Palette.team(0.9))
	clear(g, 1, 39, 1, 12, 41, 12)
	box(g, 0, 41, 0, 13, 41, 13, Palette.team(0.65))
	clear(g, 1, 41, 1, 12, 41, 12)
	for l in [Vector2i(0, 0), Vector2i(12, 0), Vector2i(0, 12), Vector2i(12, 12)]:
		box(g, l.x, 42, l.y, l.x + 1, 45, l.y + 1, Palette.WOOD_DARK)
	box(g, 5, 42, 12, 8, 43, 13, Palette.METAL_DARK)
	box(g, 6, 42, 13, 7, 43, 13, Palette.GOLD)
	# stepped team roof, pennant on top
	box(g, 0, 46, 0, 13, 46, 13, Palette.team(0.75))
	box(g, 1, 47, 1, 12, 47, 12, Palette.team(1.0))
	box(g, 3, 48, 3, 10, 48, 10, Palette.team(0.85))
	box(g, 5, 49, 5, 8, 49, 8, Palette.team(1.0))
	box(g, 6, 50, 6, 7, 56, 6, Palette.METAL)
	box(g, 8, 52, 6, 11, 55, 6, Palette.team(1.0))
	return g


## Concrete wall block filling the tile so runs of walls join up: dark seams at
## the tile corners, a team band, an inset cap and rebar poking out.
static func _wall() -> VoxelGrid:
	var g := VoxelGrid.new(16, 15, 16)
	box(g, 0, 0, 0, 15, 10, 15, Palette.CONCRETE)
	box(g, 0, 0, 0, 15, 1, 15, Palette.CONCRETE_DARK)
	grit(g, Palette.CONCRETE, Palette.CONCRETE_DARK, 10, 9)
	grit(g, Palette.CONCRETE, Palette.STONE, 8, 10)
	for c in [Vector2i(0, 0), Vector2i(15, 0), Vector2i(0, 15), Vector2i(15, 15)]:
		box(g, c.x, 2, c.y, c.x, 10, c.y, Palette.CONCRETE_DARK)
	box(g, 0, 6, 0, 15, 8, 15, Palette.team(0.85))
	box(g, 1, 11, 1, 14, 11, 14, Palette.CONCRETE_DARK)
	box(g, 3, 12, 3, 12, 12, 12, Palette.CONCRETE)
	for p in [Vector3i(4, 13, 6), Vector3i(10, 13, 9), Vector3i(7, 13, 4), Vector3i(11, 13, 12)]:
		box(g, p.x, 12, p.z, p.x, p.y + hash100(p.x, 0, p.z) % 2, p.z, Palette.RUST)
	dot(g, 7, 14, 4, Palette.RUST_DARK)
	return g


## Workshop: plank shed with a gear sign on its team gable, a metal lean-to, a
## brick chimney with embers, and a workbench under a team awning.
static func _workshop() -> VoxelGrid:
	var g := VoxelGrid.new(30, 33, 30)
	box(g, 1, 0, 1, 28, 0, 28, Palette.CONCRETE_DARK)
	for x in range(3, 18):
		box(g, x, 1, 4, x, 11, 19, Palette.WOOD if (x / 2) % 2 == 0 else Palette.WOOD_DARK)
	for z in range(4, 20):
		var c := Palette.WOOD if (z / 2) % 2 == 0 else Palette.WOOD_DARK
		box(g, 3, 1, z, 3, 11, z, c)
		box(g, 17, 1, z, 17, 11, z, c)
	clear(g, 7, 1, 19, 12, 6, 19)
	box(g, 7, 1, 18, 12, 6, 18, Palette.WOOD_DARK)
	box(g, 9, 1, 18, 10, 6, 18, Palette.METAL_DARK)
	gable_z(g, 1, 19, 2, 21, 12, 2, Palette.team(1.0), Palette.team(0.82))
	# gear sign above the door
	disc_z(g, 10.0, 9.5, 20, 2.6, Palette.GOLD, 1.0)
	for o in [Vector2i(0, 3), Vector2i(0, -3), Vector2i(3, 0), Vector2i(-3, 0)]:
		dot(g, 10 + o.x - (1 if o.x > 0 else 0), 9 + o.y, 20, Palette.GOLD)
	# metal lean-to with a sloping team roof, open to the south
	box(g, 19, 1, 8, 27, 8, 21, Palette.METAL)
	for z in range(8, 22, 2):
		box(g, 27, 1, z, 27, 8, z, Palette.METAL_DARK)
	clear(g, 20, 1, 21, 26, 6, 21)
	box(g, 20, 1, 15, 26, 1, 20, Palette.METAL_DARK)
	box(g, 22, 2, 17, 24, 4, 18, Palette.METAL)
	for x in range(18, 29):
		var yr := 11 - (x - 18) / 4
		for z in range(7, 23):
			box(g, x, 9, z, x, yr, z, Palette.team(0.9) if z % 2 == 0 else Palette.team(0.72))
	# brick chimney through the roof, embers glowing in its mouth
	box(g, 13, 1, 6, 15, 30, 8, Palette.BRICK)
	grit(g, Palette.BRICK, Palette.RUST_DARK, 30, 12)
	box(g, 12, 30, 5, 16, 31, 9, Palette.METAL_DARK)
	box(g, 13, 31, 6, 15, 31, 8, Palette.EMBER)
	box(g, 14, 31, 7, 14, 31, 7, Palette.GOLD)
	# workbench under a team awning: vise, tools, a spare gear
	box(g, 2, 9, 21, 13, 9, 26, Palette.team(0.75))
	box(g, 2, 1, 26, 2, 8, 26, Palette.WOOD_DARK)
	box(g, 13, 1, 26, 13, 8, 26, Palette.WOOD_DARK)
	for x in [4, 11]:
		box(g, x, 1, 23, x, 3, 23, Palette.WOOD_DARK)
		box(g, x, 1, 25, x, 3, 25, Palette.WOOD_DARK)
	box(g, 3, 4, 23, 12, 4, 25, Palette.WOOD)
	box(g, 4, 5, 24, 5, 6, 24, Palette.METAL)
	box(g, 8, 5, 24, 9, 5, 24, Palette.METAL_DARK)
	disc_z(g, 11.0, 6.0, 24, 1.3, Palette.GOLD)
	crate(g, 22, 1, 24, 3)
	barrel(g, 25, 1, 24, 5, Palette.RUST)
	return g


# --- enclaves (neutral gold until captured, then team colour) ---------------

## Rail clan: a team-boilered locomotive and tender on rails, a station platform
## with a team canopy, and a water tower.
static func _rail_clan() -> VoxelGrid:
	var g := VoxelGrid.new(46, 31, 46)
	# ballast, sleepers, rails across the whole site
	box(g, 0, 0, 24, 45, 0, 35, Palette.STONE.darkened(0.25))
	grit(g, Palette.STONE.darkened(0.25), Palette.CONCRETE_DARK, 30, 13)
	for x in range(0, 46, 3):
		box(g, x, 1, 25, x + 1, 1, 34, Palette.WOOD_DARK)
	box(g, 0, 2, 27, 45, 2, 27, Palette.METAL)
	box(g, 0, 2, 32, 45, 2, 32, Palette.METAL)
	# locomotive (facing east): frame, wheels, rods
	box(g, 8, 4, 26, 36, 6, 33, Palette.METAL_DARK)
	for cx in [12.5, 18.5, 24.5]:
		for z in [25, 34]:
			disc_z(g, cx, 5.0, z, 3.0, Palette.METAL)
			disc_z(g, cx, 5.0, z, 1.0, Palette.RUST)
	for z in [25, 34]:
		disc_z(g, 31.5, 4.0, z, 2.0, Palette.METAL)
	box(g, 12, 5, 24, 25, 5, 24, Palette.METAL_DARK)
	box(g, 12, 5, 35, 25, 5, 35, Palette.METAL_DARK)
	# team boiler with brass bands, dark smokebox, headlamp
	for x in range(16, 34):
		disc_x(g, x, 11.0, 29.5, 4.6, Palette.team(1.0))
	for x in [20, 26, 32]:
		disc_x(g, x, 11.0, 29.5, 4.7, Palette.GOLD)
	for x in range(34, 37):
		disc_x(g, x, 11.0, 29.5, 4.6, Palette.METAL_DARK)
	box(g, 37, 12, 29, 37, 13, 30, Palette.GOLD)
	box(g, 37, 8, 27, 37, 9, 32, Palette.team(0.6))
	# smokestack and steam dome
	cyl(g, 32.5, 29.5, 1.9, 15, 20, Palette.METAL_DARK)
	cyl(g, 32.5, 29.5, 2.6, 21, 22, Palette.METAL_DARK)
	cyl(g, 32.5, 29.5, 1.5, 22, 22, Palette.ASPHALT)
	cyl(g, 25.5, 29.5, 2.1, 15, 16, Palette.GOLD)
	cyl(g, 25.5, 29.5, 1.2, 17, 17, Palette.GOLD)
	# cab with windows and an overhanging roof
	box(g, 8, 7, 25, 15, 19, 34, Palette.team(0.8))
	for z in [25, 34]:
		box(g, 10, 13, z, 13, 16, z, Palette.GLASS)
	box(g, 15, 15, 26, 15, 17, 28, Palette.GLASS)
	box(g, 15, 15, 31, 15, 17, 33, Palette.GLASS)
	box(g, 7, 20, 24, 16, 20, 35, Palette.METAL_DARK)
	box(g, 8, 21, 26, 15, 21, 33, Palette.METAL_DARK)
	# cowcatcher
	for i in 3:
		for z in range(27, 33, 2):
			box(g, 37 + i, 2, z, 37 + i, 6 - 2 * i, z, Palette.METAL)
	box(g, 37, 6, 27, 37, 6, 32, Palette.METAL)
	# coal tender
	box(g, 1, 4, 26, 7, 6, 33, Palette.METAL_DARK)
	box(g, 1, 7, 26, 7, 12, 33, Palette.team(0.65))
	box(g, 2, 13, 27, 6, 13, 32, Palette.ASPHALT)
	for z in [25, 34]:
		disc_z(g, 4.0, 4.0, z, 2.0, Palette.METAL)
	# station platform with a safety line, team canopy on posts, sign
	box(g, 2, 0, 6, 43, 3, 21, Palette.CONCRETE)
	box(g, 2, 0, 21, 43, 3, 21, Palette.CONCRETE_DARK)
	box(g, 2, 3, 19, 43, 3, 20, Palette.GOLD)
	for x in [5, 18, 31]:
		for z in [8, 17]:
			box(g, x, 4, z, x, 14, z, Palette.METAL_DARK)
	for x in range(3, 34):
		box(g, x, 15, 6, x, 15, 19, Palette.team(1.0) if (x / 2) % 2 == 0 else Palette.team(0.8))
	box(g, 14, 11, 19, 23, 13, 19, Palette.WOOD_DARK)
	for x in range(15, 23, 2):
		dot(g, x, 12, 20, Palette.GOLD)
	crate(g, 7, 4, 10, 3)
	crate(g, 10, 4, 10, 3)
	crate(g, 8, 7, 10, 3)
	barrel(g, 25, 4, 11, 5, Palette.RUST)
	# water tower at the east end of the platform
	for l in [Vector2i(37, 7), Vector2i(43, 7), Vector2i(37, 14), Vector2i(43, 14)]:
		box(g, l.x, 4, l.y, l.x, 18, l.y, Palette.WOOD_DARK)
	cyl(g, 40.5, 11.0, 4.2, 19, 25, Palette.WOOD)
	cyl(g, 40.5, 11.0, 4.3, 20, 20, Palette.METAL_DARK)
	cyl(g, 40.5, 11.0, 4.3, 24, 24, Palette.METAL_DARK)
	cone(g, 40.5, 11.0, 4.8, 0.8, 26, 30, Palette.team(0.85))
	box(g, 36, 19, 10, 36, 19, 11, Palette.METAL_DARK)
	box(g, 35, 15, 10, 35, 18, 11, Palette.METAL_DARK)
	grit(g, Palette.CONCRETE, Palette.CONCRETE_DARK, 8, 14)
	return g


## Signal keepers: a tall banded lattice radio mast (team / white sections) with
## a big dish facing south, guy wires, a team-roofed bunker and a generator.
static func _signal_keepers() -> VoxelGrid:
	var g := VoxelGrid.new(46, 71, 46)
	box(g, 13, 0, 8, 32, 2, 25, Palette.CONCRETE)
	box(g, 13, 2, 8, 32, 2, 25, Palette.CONCRETE_DARK)
	clear(g, 14, 2, 9, 31, 2, 24)
	# lattice mast: 4 tapering legs, girts and X braces per 8-voxel section
	var cx := 22.5
	var cz := 16.5
	var y_top := 66
	for y in range(3, y_top + 1):
		var s := lerpf(6.0, 1.5, float(y - 3) / float(y_top - 3))
		var xl := floori(cx - s)
		var zl := floori(cz - s)
		var c := Palette.team(1.0) if ((y - 3) / 8) % 2 == 0 else Palette.BONE
		for x in [xl, 45 - xl]:
			for z in [zl, 33 - zl]:
				dot(g, x, y, z, c)
	for y0 in range(3, y_top, 8):
		var y1 := mini(y0 + 8, y_top)
		var s0 := lerpf(6.0, 1.5, float(y0 - 3) / float(y_top - 3))
		var s1 := lerpf(6.0, 1.5, float(y1 - 3) / float(y_top - 3))
		var a := floori(cx - s0)
		var b := floori(cx - s1)
		var az := floori(cz - s0)
		var bz := floori(cz - s1)
		for z in [az, 33 - az]:
			var zt := bz if z == az else 33 - bz
			g.line(Vector3i(a, y0, z), Vector3i(45 - b, y1, zt), Palette.METAL)
			g.line(Vector3i(45 - a, y0, z), Vector3i(b, y1, zt), Palette.METAL)
		for x in [a, 45 - a]:
			var xt := b if x == a else 45 - b
			g.line(Vector3i(x, y0, az), Vector3i(xt, y1, 33 - bz), Palette.METAL)
			g.line(Vector3i(x, y0, 33 - az), Vector3i(xt, y1, bz), Palette.METAL)
		var gc := Palette.team(0.75) if ((y0 - 3) / 8) % 2 == 0 else Palette.METAL_DARK
		box(g, b, y1, bz, 45 - b, y1, bz, gc)
		box(g, b, y1, 33 - bz, 45 - b, y1, 33 - bz, gc)
		box(g, b, y1, bz, b, y1, 33 - bz, gc)
		box(g, 45 - b, y1, bz, 45 - b, y1, 33 - bz, gc)
	box(g, 22, y_top + 1, 16, 23, y_top + 2, 17, Palette.METAL_DARK)
	box(g, 22, y_top + 3, 16, 23, y_top + 3, 17, Palette.EMBER)
	dot(g, 22, y_top + 4, 16, Palette.METAL)
	# big dish on the south face of the mast, concave towards the camera
	var dy := 44.0
	for y in range(floori(dy - 7.5), ceili(dy + 7.5) + 1):
		for x in range(floori(cx - 7.5), ceili(cx + 7.5) + 1):
			var r2 := (x + 0.5 - cx) * (x + 0.5 - cx) + (y + 0.5 - dy) * (y + 0.5 - dy)
			if r2 <= 7.5 * 7.5:
				var z := 22 + int(r2 / 20.0)
				dot(g, x, y, z, Palette.BONE if r2 < 6.3 * 6.3 else Palette.CONCRETE)
				if r2 < 4.0 * 4.0:
					dot(g, x, y, 21, Palette.METAL_DARK)
	box(g, 22, 43, 18, 23, 44, 21, Palette.METAL_DARK)
	for e in [Vector2i(16, 44), Vector2i(29, 44), Vector2i(22, 50), Vector2i(22, 38)]:
		g.line(Vector3i(e.x, e.y, 24), Vector3i(22, 44, 29), Palette.METAL_DARK)
	box(g, 22, 43, 29, 23, 44, 30, Palette.team(1.0))
	# bunker with a team roof, door and a small rooftop dish
	box(g, 4, 0, 28, 18, 9, 41, Palette.CONCRETE)
	box(g, 4, 0, 28, 18, 1, 41, Palette.CONCRETE_DARK)
	box(g, 3, 10, 27, 19, 11, 42, Palette.team(0.9))
	box(g, 3, 11, 27, 19, 11, 27, Palette.team(0.7))
	box(g, 9, 0, 41, 12, 6, 41, Palette.METAL_DARK)
	box(g, 6, 5, 41, 7, 6, 41, Palette.GLASS)
	box(g, 14, 5, 41, 15, 6, 41, Palette.GLASS)
	box(g, 13, 12, 33, 13, 13, 33, Palette.METAL)
	for x in range(10, 17):
		for z in range(30, 37):
			var d2 := (x - 13) * (x - 13) + (z - 33) * (z - 33)
			if d2 <= 9:
				dot(g, x, 14 + (1 if d2 > 4 else 0), z, Palette.BONE)
	# generator with radiator fins and a cable to the mast
	box(g, 29, 0, 30, 38, 6, 38, Palette.team(0.75))
	box(g, 29, 7, 30, 38, 7, 38, Palette.METAL_DARK)
	for x in range(30, 38, 2):
		box(g, x, 2, 38, x, 5, 38, Palette.METAL_DARK)
	box(g, 36, 8, 32, 37, 11, 33, Palette.METAL)
	g.line(Vector3i(30, 1, 30), Vector3i(25, 3, 24), Palette.ASPHALT)
	grit(g, Palette.CONCRETE, Palette.CONCRETE_DARK, 10, 15)
	return g


## Dam wardens: a stepped concrete dam holding back a reservoir, a spillway
## pouring into a channel that turns a water wheel, team sluice gates and
## railing, a team-roofed wheelhouse and an irrigated plot.
static func _dam_wardens() -> VoxelGrid:
	var g := VoxelGrid.new(46, 34, 46)
	# reservoir behind the dam
	box(g, 0, 0, 0, 45, 19, 9, Palette.WATER)
	grit(g, Palette.WATER, Palette.WATER.lightened(0.15), 10, 16)
	# dam body: vertical north face, stepped south face
	for y in range(0, 25):
		box(g, 0, y, 10, 45, y, 22 - (y * 8) / 24, Palette.CONCRETE)
	grit(g, Palette.CONCRETE, Palette.CONCRETE_DARK, 10, 17)
	for y in range(0, 25, 6):
		box(g, 0, y, 22 - (y * 8) / 24, 45, y, 22 - (y * 8) / 24, Palette.CONCRETE_DARK)
	box(g, 0, 25, 10, 45, 25, 14, Palette.CONCRETE_DARK)
	# team railing along both edges of the crest
	for z in [10, 14]:
		for x in range(0, 46, 3):
			box(g, x, 26, z, x, 27, z, Palette.team(1.0))
		box(g, 0, 28, z, 45, 28, z, Palette.team(0.75))
	# spillway notch and the waterfall down the face into a channel
	clear(g, 19, 20, 10, 26, 28, 14)
	box(g, 19, 19, 10, 26, 19, 14, Palette.WATER)
	for y in range(1, 20):
		var z := 23 - (y * 8) / 24
		box(g, 19, y, z, 26, y, z, Palette.WATER)
	grit(g, Palette.WATER, Palette.FOAM, 18, 18)
	box(g, 18, 0, 23, 18, 3, 45, Palette.CONCRETE_DARK)
	box(g, 27, 0, 23, 27, 3, 45, Palette.CONCRETE_DARK)
	box(g, 19, 0, 23, 26, 1, 45, Palette.WATER)
	box(g, 19, 2, 23, 26, 2, 25, Palette.FOAM)
	# team sluice gates on the dam face, with winch wheels on the crest
	for x0 in [5, 33]:
		for y in range(4, 19):
			var z := 23 - (y * 8) / 24
			box(g, x0, y, z, x0 + 7, y, z, Palette.team(1.0))
			dot(g, x0, y, z, Palette.METAL_DARK)
			dot(g, x0 + 7, y, z, Palette.METAL_DARK)
		box(g, x0, 19, 17, x0 + 7, 19, 17, Palette.METAL_DARK)
		disc_z(g, x0 + 4.0, 29.5, 12, 2.0, Palette.GOLD, 0.8)
		box(g, x0 + 3, 26, 12, x0 + 4, 28, 12, Palette.METAL_DARK)
	# winch house on the crest
	box(g, 29, 26, 10, 31, 31, 14, Palette.CONCRETE)
	box(g, 28, 32, 9, 32, 32, 15, Palette.team(0.9))
	# water wheel turning in the channel: rims, spokes, paddles, axle on piers
	var wc := Vector2(9.5, 33.5)  # (y, z) centre
	for x in [20, 25]:
		disc_x(g, x, wc.x, wc.y, 7.5, Palette.WOOD, 6.3)
		for k in 8:
			var ang := k * PI / 4.0
			g.line(Vector3i(x, int(wc.x), int(wc.y)),
					Vector3i(x, roundi(wc.x + sin(ang) * 6.5 - 0.5), roundi(wc.y + cos(ang) * 6.5 - 0.5)), Palette.WOOD_DARK)
	for k in 12:
		var ang := k * PI / 6.0 + 0.2
		var py := roundi(wc.x + sin(ang) * 7.0 - 0.5)
		var pz := roundi(wc.y + cos(ang) * 7.0 - 0.5)
		box(g, 20, py, pz, 25, py, pz, Palette.WOOD)
	box(g, 16, 2, 32, 17, 9, 34, Palette.CONCRETE_DARK)
	box(g, 28, 2, 32, 29, 9, 34, Palette.CONCRETE_DARK)
	box(g, 16, 9, 33, 31, 9, 33, Palette.METAL)
	# wheelhouse with a team gable roof (ridge north-south)
	box(g, 32, 0, 27, 43, 10, 41, Palette.CONCRETE)
	box(g, 32, 0, 27, 43, 1, 41, Palette.CONCRETE_DARK)
	for z in range(28, 41, 4):
		box(g, 32, 5, z, 32, 7, z + 1, Palette.GLASS)
	box(g, 36, 0, 41, 39, 6, 41, Palette.WOOD_DARK)
	box(g, 30, 9, 33, 31, 9, 33, Palette.METAL)
	gable_z(g, 31, 44, 26, 42, 11, 2, Palette.team(1.0), Palette.team(0.82))
	# irrigated plot west of the channel: crop rows and a ditch
	box(g, 2, 0, 26, 15, 0, 43, Palette.SOIL)
	box(g, 2, 0, 34, 15, 0, 34, Palette.WATER)
	for z in range(27, 44, 2):
		if z == 33 or z == 35:
			continue
		for x in range(3, 15):
			if hash100(x, 0, z, 19) < 75:
				box(g, x, 1, z, x, 1 + hash100(x, 1, z, 19) % 2, z, Palette.CROP)
	for i in range(2, 16, 3):
		box(g, i, 1, 44, i, 4, 44, Palette.team(0.8))
	box(g, 2, 3, 44, 15, 3, 44, Palette.team(0.65))
	return g


## Bone riders: painted hide tipis with team bands and pennants, a great bone
## arch crowned with a horned skull, team hides hanging from it, a campfire and
## a totem.
static func _bone_riders() -> VoxelGrid:
	var g := VoxelGrid.new(46, 34, 46)
	box(g, 2, 0, 2, 43, 0, 43, Palette.SOIL)
	grit(g, Palette.SOIL, Palette.SOIL.darkened(0.2), 30, 20)
	_tipi(g, 12.5, 12.5, 8.5, 27)
	_tipi(g, 34.5, 11.5, 7.5, 24)
	_tipi(g, 10.5, 34.0, 6.5, 21)
	# bone arch: two curved tusks meeting under a horned skull
	for side in [0, 1]:
		for i in 41:
			var t := i / 40.0
			var p := Vector2(25.0, 0.0).lerp(Vector2(25.0, 24.0), t).lerp(
					Vector2(25.0, 24.0).lerp(Vector2(33.0, 27.0), t), t)
			var th := 2 if t < 0.6 else 1
			var x := roundi(p.x) if side == 0 else 66 - roundi(p.x)
			box(g, x - th + 1, roundi(p.y), 34, x + th - 1, roundi(p.y) + 1, 36, Palette.BONE)
	box(g, 30, 25, 33, 36, 30, 37, Palette.BONE)
	box(g, 31, 27, 37, 32, 28, 37, Palette.METAL_DARK)
	box(g, 34, 27, 37, 35, 28, 37, Palette.METAL_DARK)
	box(g, 32, 24, 36, 34, 24, 37, Palette.BONE)
	for s in [-1, 1]:
		var bx: int = 33 + s * 3
		g.line(Vector3i(bx, 29, 35), Vector3i(33 + s * 7, 31, 35), Palette.BONE)
		g.line(Vector3i(33 + s * 7, 31, 35), Vector3i(33 + s * 8, 33, 36), Palette.BONE)
	for x0 in [26, 38]:
		box(g, x0, 12, 37, x0 + 1, 20, 37, Palette.team(1.0))
		box(g, x0, 12, 37, x0 + 1, 12, 37, Palette.team(0.6))
		box(g, x0, 16, 37, x0 + 1, 16, 37, Palette.team(0.6))
	# campfire ringed with stones
	for k in 8:
		var a := k * PI / 4.0
		box(g, roundi(28.0 + cos(a) * 2.5), 1, roundi(24.0 + sin(a) * 2.5),
				roundi(28.0 + cos(a) * 2.5), 1, roundi(24.0 + sin(a) * 2.5), Palette.STONE)
	box(g, 27, 1, 23, 28, 2, 24, Palette.EMBER)
	dot(g, 27, 3, 24, Palette.GOLD)
	g.line(Vector3i(25, 1, 22), Vector3i(30, 1, 26), Palette.WOOD_DARK)
	# totem: carved post, team banner, horned skull on top
	box(g, 21, 1, 23, 22, 18, 24, Palette.WOOD)
	for y in [5, 10, 15]:
		box(g, 21, y, 23, 22, y, 24, Palette.WOOD_DARK)
	box(g, 19, 14, 25, 24, 14, 25, Palette.WOOD_DARK)
	box(g, 20, 8, 25, 23, 13, 25, Palette.team(0.9))
	box(g, 20, 19, 22, 23, 21, 25, Palette.BONE)
	dot(g, 20, 20, 25, Palette.METAL_DARK)
	dot(g, 23, 20, 25, Palette.METAL_DARK)
	g.line(Vector3i(19, 21, 23), Vector3i(17, 24, 23), Palette.BONE)
	g.line(Vector3i(24, 21, 23), Vector3i(26, 24, 23), Palette.BONE)
	# a few rib bones curving out of the ground along the edge
	for b in [Vector2i(3, 24), Vector2i(41, 26), Vector2i(23, 42)]:
		g.line(Vector3i(b.x, 1, b.y), Vector3i(b.x, 5, b.y + 1), Palette.BONE)
		g.line(Vector3i(b.x, 5, b.y + 1), Vector3i(b.x + 1, 7, b.y + 3), Palette.BONE)
	return g


## Hide tipi: banded hide cone with team bands, dark door facing south, crossed
## poles out of the top and a team pennant.
static func _tipi(g: VoxelGrid, cx: float, cz: float, r: float, h: int) -> void:
	for y in range(1, h + 1):
		var rr := lerpf(r, 1.0, float(y - 1) / float(h - 1))
		for z in range(floori(cz - rr), ceili(cz + rr) + 1):
			for x in range(floori(cx - rr), ceili(cx + rr) + 1):
				var dx := x + 0.5 - cx
				var dz := z + 0.5 - cz
				if dx * dx + dz * dz > rr * rr:
					continue
				var sector := int(floor((atan2(dz, dx) + PI) / (PI / 5.0)))
				var c := Palette.HIDE.lightened(0.18) if sector % 2 == 0 else Palette.HIDE
				if y >= 3 and y <= 5:
					c = Palette.team(0.85)
				elif y == h * 2 / 3:
					c = Palette.team(0.6)
				elif y > h * 2 / 3:
					c = Palette.team(1.0)
				dot(g, x, y, z, c)
	# door
	for y in range(1, 9):
		var hw := 3 - (y * 3) / 9
		var rr := lerpf(r, 1.0, float(y - 1) / float(h - 1))
		var zf := floori(cz + rr)
		box(g, floori(cx) - hw, y, zf - 1, floori(cx) + hw, y, zf, Palette.WOOD_DARK)
	# poles and pennant
	var top := Vector3i(floori(cx), h - 2, floori(cz))
	for o in [Vector3i(-2, 6, -2), Vector3i(2, 6, -1), Vector3i(0, 7, 2)]:
		g.line(top, top + o, Palette.WOOD_DARK)
	box(g, top.x + 1, h + 3, top.z + 2, top.x + 4, h + 5, top.z + 2, Palette.team(1.0))


## Foundry children: brick furnace hall under a team roof with a glowing mouth
## and a molten channel, a very tall chimney with team bands and embers, a
## conveyor from a scrap heap, and a team war rig being built.
static func _foundry_children() -> VoxelGrid:
	var g := VoxelGrid.new(46, 60, 46)
	box(g, 1, 0, 1, 44, 0, 44, Palette.ASPHALT)
	grit(g, Palette.ASPHALT, Palette.METAL_DARK, 25, 21)
	# furnace hall
	box(g, 4, 1, 12, 28, 16, 34, Palette.BRICK)
	grit(g, Palette.BRICK, Palette.RUST_DARK, 25, 22)
	grit(g, Palette.BRICK, Palette.COPPER, 6, 23)
	for x in [4, 16, 28]:
		box(g, x, 1, 34, x, 16, 35, Palette.METAL_DARK)
	box(g, 4, 1, 12, 28, 2, 34, Palette.METAL_DARK)
	gable_x(g, 3, 29, 10, 36, 17, 2, Palette.team(1.0), Palette.team(0.82))
	for x in [8, 20]:
		box(g, x, 23, 21, x + 2, 25, 24, Palette.METAL_DARK)
	# arched furnace mouth glowing with embers
	clear(g, 11, 1, 33, 21, 8, 34)
	clear(g, 12, 9, 33, 20, 9, 34)
	clear(g, 13, 10, 33, 19, 10, 34)
	box(g, 11, 1, 32, 21, 10, 32, Palette.EMBER)
	box(g, 11, 1, 33, 21, 1, 34, Palette.EMBER)
	box(g, 14, 4, 32, 18, 7, 32, Palette.GOLD)
	box(g, 10, 1, 35, 10, 9, 35, Palette.METAL_DARK)
	box(g, 22, 1, 35, 22, 9, 35, Palette.METAL_DARK)
	box(g, 10, 11, 35, 22, 11, 35, Palette.METAL_DARK)
	# molten channel into ingot moulds
	box(g, 14, 0, 35, 18, 1, 41, Palette.METAL_DARK)
	box(g, 15, 1, 35, 17, 1, 41, Palette.EMBER)
	box(g, 12, 0, 41, 20, 2, 44, Palette.METAL_DARK)
	for x in [13, 16, 19]:
		box(g, x, 2, 42, x, 2, 43, Palette.GOLD)
	# the tall chimney with metal and team bands and an ember-lit mouth
	box(g, 31, 0, 5, 42, 4, 16, Palette.CONCRETE_DARK)
	cyl(g, 36.5, 10.5, 4.5, 5, 56, Palette.BRICK)
	grit(g, Palette.BRICK, Palette.RUST_DARK, 25, 24)
	for y in [18, 30]:
		cyl(g, 36.5, 10.5, 4.9, y, y, Palette.METAL_DARK)
	cyl(g, 36.5, 10.5, 4.8, 42, 50, Palette.team(1.0))
	cyl(g, 36.5, 10.5, 4.9, 46, 46, Palette.team(0.65))
	cyl(g, 36.5, 10.5, 5.2, 57, 58, Palette.METAL_DARK)
	cyl(g, 36.5, 10.5, 3.4, 53, 53, Palette.EMBER)
	for y in range(54, 59):
		for z in range(6, 16):
			for x in range(32, 42):
				if Vector2(x + 0.5 - 36.5, z + 0.5 - 10.5).length() <= 3.4:
					g.clear(Vector3i(x, y, z), Vector3i(x, y, z))
	# a second, smaller stack on the hall roof
	cyl(g, 8.5, 16.5, 2.4, 17, 36, Palette.METAL_DARK)
	cyl(g, 8.5, 16.5, 1.4, 36, 36, Palette.EMBER)
	# scrap heap and a conveyor up to the hall roof
	heap(g, 38.0, 36.0, 6.5, 6.0, 1, [Palette.RUST, Palette.METAL, Palette.RUST_DARK, Palette.COPPER], 25)
	for z in range(28, 31):
		g.line(Vector3i(39, 4, z), Vector3i(29, 16, z), Palette.METAL_DARK)
		g.line(Vector3i(39, 5, z), Vector3i(29, 17, z), Palette.METAL)
	box(g, 36, 1, 28, 36, 7, 28, Palette.METAL_DARK)
	box(g, 33, 1, 30, 33, 11, 30, Palette.METAL_DARK)
	# a team war rig on the apron, half built
	box(g, 2, 1, 36, 10, 3, 44, Palette.METAL_DARK)
	box(g, 3, 4, 37, 9, 7, 43, Palette.team(1.0))
	box(g, 4, 8, 38, 8, 10, 41, Palette.team(0.8))
	box(g, 5, 9, 41, 7, 9, 41, Palette.GLASS)
	box(g, 2, 1, 35, 10, 4, 35, Palette.METAL)
	return g


## Construction-site frame for a 1-tile footprint (EntityView scales it by the
## footprint in x/z): wooden corner posts with team flags and hazard-tape rails.
static func _site() -> VoxelGrid:
	var g := VoxelGrid.new(16, 12, 16)
	for c in [Vector2i(0, 0), Vector2i(15, 0), Vector2i(0, 15), Vector2i(15, 15)]:
		box(g, c.x, 0, c.y, c.x, 10, c.y, Palette.WOOD)
		box(g, c.x, 9, c.y, c.x, 11, c.y, Palette.team(1.0))
	for y in [1, 6]:
		for i in range(1, 15):
			var col := Palette.team(1.0) if (i / 2) % 2 == 0 else Palette.BONE
			dot(g, i, y, 0, col)
			dot(g, i, y, 15, col)
			dot(g, 0, y, i, col)
			dot(g, 15, y, i, col)
	return g
