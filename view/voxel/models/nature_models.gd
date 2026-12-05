class_name NatureModels
extends RefCounted
## Code-authored voxel resource nodes, ground props and ruin pieces (each fits one
## tile). Same axes as BuildingModels (high z faces the camera); all colours are
## fixed (no team parts). Uses the BuildingModels drawing helpers.

const RESOURCES := ["food_crop", "scrap_heap", "fuel_well", "tech_cache"]
const PROPS := ["grass_tuft", "flowers", "pebbles", "debris", "reeds", "ruin_wall_a", "ruin_wall_b", "ruin_slab",
		"ruin_pillar"]
const TYPES := ["food_crop", "scrap_heap", "fuel_well", "tech_cache", "grass_tuft", "flowers", "pebbles",
		"debris", "reeds", "ruin_wall_a", "ruin_wall_b", "ruin_slab", "ruin_pillar"]


static func build(type: String) -> VoxelGrid:
	match type:
		"food_crop":
			return _food_crop()
		"scrap_heap":
			return _scrap_heap()
		"fuel_well":
			return _fuel_well()
		"tech_cache":
			return _tech_cache()
		"grass_tuft":
			return _grass_tuft()
		"flowers":
			return _flowers()
		"pebbles":
			return _pebbles()
		"debris":
			return _debris()
		"reeds":
			return _reeds()
		"ruin_wall_a":
			return _ruin_wall_a()
		"ruin_wall_b":
			return _ruin_wall_b()
		"ruin_slab":
			return _ruin_slab()
		"ruin_pillar":
			return _ruin_pillar()
	return null


static func _b(g: VoxelGrid, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, c: Color) -> void:
	g.fill(Vector3i(x0, y0, z0), Vector3i(x1, y1, z1), c)


static func _p(g: VoxelGrid, x: int, y: int, z: int, c: Color) -> void:
	g.set_v(Vector3i(x, y, z), c)


static func _h(x: int, y: int, z: int, salt: int) -> int:
	return BuildingModels.hash100(x, y, z, salt)


# --- resources ---------------------------------------------------------------

## Three rows of tall corn with golden cobs and a couple of pumpkins.
static func _food_crop() -> VoxelGrid:
	var g := VoxelGrid.new(14, 11, 14)
	_b(g, 1, 0, 1, 12, 0, 12, Palette.SOIL.darkened(0.2))
	for z in [2, 6, 10]:
		_b(g, 1, 0, z, 12, 0, z + 1, Palette.SOIL)
		for x in [2, 5, 8, 11]:
			var zz: int = z + _h(x, 0, z, 30) % 2
			var h := 6 + _h(x, 1, z, 30) % 3
			_b(g, x, 1, zz, x, h, zz, Palette.CROP)
			_p(g, x - 1, 3, zz, Palette.LEAF)
			_p(g, x + 1, 4, zz, Palette.LEAF)
			_p(g, x - 1, 6, zz, Palette.LEAF_DARK)
			_p(g, x, 4, zz + 1, Palette.GOLD)
			_p(g, x, 5, zz + 1, Palette.GOLD)
			_p(g, x, h + 1, zz, Palette.GOLD.lightened(0.2))
	_b(g, 3, 1, 12, 4, 2, 13, Palette.COPPER)
	_p(g, 3, 3, 12, Palette.LEAF_DARK)
	_b(g, 9, 1, 4, 10, 2, 5, Palette.COPPER)
	return g


## Rusty junk mound with a pipe, a tyre and a girder sticking out.
static func _scrap_heap() -> VoxelGrid:
	var g := VoxelGrid.new(15, 11, 15)
	BuildingModels.heap(g, 7.5, 7.5, 7.0, 7.0, 0,
			[Palette.RUST, Palette.RUST_DARK, Palette.METAL, Palette.RUST, Palette.COPPER, Palette.METAL_DARK], 31)
	g.line(Vector3i(5, 3, 8), Vector3i(1, 9, 11), Palette.METAL)
	g.line(Vector3i(6, 3, 8), Vector3i(2, 9, 11), Palette.METAL)
	BuildingModels.disc_z(g, 10.5, 3.5, 13, 2.6, Palette.ASPHALT, 1.2)
	g.line(Vector3i(9, 4, 4), Vector3i(14, 7, 2), Palette.METAL_DARK)
	_b(g, 4, 5, 3, 7, 6, 3, Palette.CONCRETE)
	return g


## Pump-jack: skid, A-frame samson post, walking beam with a horsehead over the
## wellhead, crank and motor, an oil puddle.
static func _fuel_well() -> VoxelGrid:
	var g := VoxelGrid.new(16, 17, 14)
	_b(g, 0, 0, 3, 15, 0, 11, Palette.CONCRETE_DARK)
	_b(g, 11, 0, 9, 15, 0, 13, Palette.ASPHALT)
	_b(g, 1, 1, 4, 12, 1, 10, Palette.METAL_DARK)
	# samson post (A-frame), two sides
	for x in [6, 8]:
		g.line(Vector3i(x, 2, 4), Vector3i(x, 11, 7), Palette.RUST)
		g.line(Vector3i(x, 2, 10), Vector3i(x, 11, 7), Palette.RUST)
	_b(g, 6, 12, 6, 8, 12, 8, Palette.METAL_DARK)
	# walking beam with the horsehead
	_b(g, 2, 13, 6, 12, 14, 8, Palette.COPPER)
	_b(g, 12, 9, 6, 14, 15, 8, Palette.METAL)
	_b(g, 14, 9, 6, 14, 10, 8, Palette.METAL_DARK)
	_b(g, 12, 15, 6, 13, 15, 8, Palette.METAL)
	# polished rod down to the wellhead and its valve
	_b(g, 14, 3, 7, 14, 8, 7, Palette.METAL_DARK)
	_b(g, 13, 1, 6, 15, 2, 8, Palette.METAL_DARK)
	_p(g, 14, 3, 9, Palette.COPPER)
	_b(g, 14, 2, 9, 14, 2, 10, Palette.METAL)
	# crank, counterweights and pitman arms
	_b(g, 2, 2, 5, 4, 7, 5, Palette.RUST_DARK)
	_b(g, 2, 2, 9, 4, 7, 9, Palette.RUST_DARK)
	g.line(Vector3i(3, 6, 5), Vector3i(3, 13, 6), Palette.METAL)
	g.line(Vector3i(3, 6, 9), Vector3i(3, 13, 8), Palette.METAL)
	_b(g, 0, 2, 6, 1, 4, 8, Palette.METAL_DARK)
	return g


## Salvaged tech crate: dark metal frame with glowing cyan panels, a smaller
## crate beside it and a little antenna.
static func _tech_cache() -> VoxelGrid:
	var g := VoxelGrid.new(13, 11, 13)
	_b(g, 1, 0, 1, 8, 6, 8, Palette.METAL_DARK)
	_b(g, 2, 1, 1, 7, 5, 8, Palette.METAL)
	_b(g, 1, 1, 2, 8, 5, 7, Palette.METAL)
	_b(g, 3, 2, 1, 6, 4, 8, Palette.TECH)
	_b(g, 1, 2, 3, 8, 4, 6, Palette.TECH)
	_b(g, 2, 6, 2, 7, 6, 7, Palette.METAL)
	for x in range(2, 8, 2):
		_b(g, x, 6, 3, x, 6, 6, Palette.TECH)
	_b(g, 8, 0, 8, 11, 3, 11, Palette.METAL_DARK)
	_b(g, 8, 1, 8, 11, 2, 11, Palette.TECH)
	_b(g, 9, 3, 9, 10, 3, 10, Palette.METAL)
	_b(g, 2, 7, 2, 2, 9, 2, Palette.METAL_DARK)
	_p(g, 2, 10, 2, Palette.TECH)
	return g


# --- ground props --------------------------------------------------------------

static func _grass_tuft() -> VoxelGrid:
	var g := VoxelGrid.new(5, 4, 5)
	var blades := [Vector3i(1, 2, 2), Vector3i(2, 3, 2), Vector3i(3, 2, 1), Vector3i(2, 1, 3), Vector3i(3, 2, 3),
			Vector3i(1, 1, 1), Vector3i(0, 1, 3), Vector3i(4, 1, 2)]
	var cols := [Palette.LEAF, Palette.LEAF_DARK, Palette.CROP]
	for i in blades.size():
		var b: Vector3i = blades[i]
		_b(g, b.x, 0, b.z, b.x, b.y, b.z, cols[i % 3])
	return g


static func _flowers() -> VoxelGrid:
	var g := VoxelGrid.new(6, 4, 6)
	var heads := [[Vector3i(1, 2, 1), Palette.GOLD], [Vector3i(4, 3, 2), Palette.PETAL_RED],
			[Vector3i(2, 2, 4), Palette.PETAL_VIOLET], [Vector3i(4, 1, 4), Palette.BONE]]
	for h in heads:
		var p: Vector3i = h[0]
		_b(g, p.x, 0, p.z, p.x, p.y - 1, p.z, Palette.LEAF_DARK)
		_p(g, p.x, p.y, p.z, h[1])
	_p(g, 0, 0, 2, Palette.LEAF)
	_p(g, 3, 0, 3, Palette.LEAF)
	_p(g, 5, 0, 1, Palette.LEAF)
	return g


static func _pebbles() -> VoxelGrid:
	var g := VoxelGrid.new(6, 2, 6)
	_b(g, 0, 0, 0, 1, 1, 1, Palette.STONE)
	_b(g, 3, 0, 1, 4, 0, 2, Palette.CONCRETE)
	_p(g, 2, 0, 4, Palette.CONCRETE_DARK)
	_b(g, 4, 0, 4, 5, 0, 4, Palette.STONE.darkened(0.15))
	return g


static func _debris() -> VoxelGrid:
	var g := VoxelGrid.new(8, 3, 8)
	_b(g, 0, 0, 1, 2, 1, 3, Palette.CONCRETE)
	_p(g, 2, 1, 1, Palette.CONCRETE_DARK)
	_b(g, 4, 0, 4, 6, 0, 6, Palette.CONCRETE_DARK)
	_p(g, 5, 1, 5, Palette.CONCRETE)
	g.line(Vector3i(1, 2, 2), Vector3i(4, 0, 0), Palette.RUST)
	_b(g, 1, 0, 6, 3, 0, 7, Palette.RUST_DARK)
	_p(g, 6, 0, 2, Palette.METAL)
	return g


static func _reeds() -> VoxelGrid:
	var g := VoxelGrid.new(6, 10, 6)
	var stems := [Vector3i(1, 8, 1), Vector3i(3, 9, 2), Vector3i(2, 6, 4), Vector3i(4, 7, 4), Vector3i(0, 5, 3)]
	for i in stems.size():
		var s: Vector3i = stems[i]
		_b(g, s.x, 0, s.z, s.x, s.y - 2, s.z, Palette.LEAF_DARK if i % 2 == 0 else Palette.CROP)
		if i < 3:
			_b(g, s.x, s.y - 1, s.z, s.x, s.y, s.z, Palette.WOOD)
		else:
			_p(g, s.x, s.y - 1, s.z, Palette.CROP)
	return g


# --- ruins --------------------------------------------------------------------

## Weathers concrete: dark stains, light chips, moss near the ground.
static func _weather(g: VoxelGrid, salt: int) -> void:
	BuildingModels.grit(g, Palette.CONCRETE, Palette.CONCRETE_DARK, 14, salt)
	BuildingModels.grit(g, Palette.CONCRETE, Palette.STONE, 10, salt + 1)
	for z in g.size.z:
		for x in g.size.x:
			for y in 3:
				var c: Variant = g.get_v(Vector3i(x, y, z))
				if c != null and _h(x, y, z, salt + 2) < 30 - y * 10:
					_p(g, x, y, z, Palette.LEAF_DARK)


## Broken straight wall: jagged top, a window hole, rebar and rubble at its foot.
static func _ruin_wall_a() -> VoxelGrid:
	var g := VoxelGrid.new(16, 20, 7)
	var tops := [6, 9, 13, 16, 18, 17, 15, 12, 13, 14, 11, 8, 6, 5, 3, 2]
	for x in 16:
		_b(g, x, 0, 2, x, tops[x], 4, Palette.CONCRETE)
	g.clear(Vector3i(6, 7, 2), Vector3i(8, 10, 4))
	_b(g, 6, 6, 2, 8, 6, 4, Palette.CONCRETE_DARK)
	_weather(g, 40)
	for r in [Vector2i(4, 18), Vector2i(9, 16), Vector2i(12, 11)]:
		g.line(Vector3i(r.x, tops[r.x], 3), Vector3i(r.x + 1, r.y, 3), Palette.RUST)
	for p in [Vector3i(1, 0, 5), Vector3i(10, 0, 5), Vector3i(13, 0, 1), Vector3i(3, 0, 0)]:
		_b(g, p.x, 0, p.z, p.x + 1, _h(p.x, 0, p.z, 41) % 2, p.z + 1, Palette.CONCRETE_DARK)
	return g


## Broken corner: an L of walls with a doorway, rubble heaped in the corner.
static func _ruin_wall_b() -> VoxelGrid:
	var g := VoxelGrid.new(16, 16, 16)
	for x in range(1, 15):
		var h := 14 - absi(x - 4) - (_h(x, 0, 0, 42) % 3)
		_b(g, x, 0, 1, x, maxi(h, 2), 3, Palette.CONCRETE)
	for z in range(1, 15):
		var h := 13 - z / 2 - (_h(0, 0, z, 43) % 3)
		_b(g, 1, 0, z, 3, maxi(h, 1), z, Palette.CONCRETE)
	g.clear(Vector3i(1, 0, 7), Vector3i(3, 6, 9))
	_b(g, 1, 7, 7, 3, 7, 9, Palette.CONCRETE_DARK)
	_weather(g, 44)
	BuildingModels.heap(g, 5.5, 5.5, 3.5, 2.5, 0, [Palette.CONCRETE, Palette.CONCRETE_DARK, Palette.STONE], 45)
	g.line(Vector3i(4, 10, 2), Vector3i(6, 14, 2), Palette.RUST)
	g.line(Vector3i(2, 9, 4), Vector3i(2, 12, 6), Palette.RUST)
	return g


## Fallen floor slab, tilted and cracked, grass on top, rebar along its edge.
static func _ruin_slab() -> VoxelGrid:
	var g := VoxelGrid.new(16, 7, 14)
	for x in range(1, 15):
		var y := (x - 1) * 4 / 13
		_b(g, x, y, 2, x, y + 1, 11, Palette.CONCRETE)
		if y > 0:
			_b(g, x, 0, 2, x, y - 1, 2, Palette.CONCRETE_DARK)
	g.clear(Vector3i(8, 0, 6), Vector3i(8, 6, 7))
	_weather(g, 46)
	for x in range(1, 15):
		for z in range(2, 12):
			if _h(x, 9, z, 47) < 18:
				var y := (x - 1) * 4 / 13 + 2
				_p(g, x, y, z, Palette.LEAF if _h(x, 1, z, 47) % 2 == 0 else Palette.LEAF_DARK)
	for z in [3, 6, 9]:
		g.line(Vector3i(14, 5, z), Vector3i(15, 6, z + 1), Palette.RUST)
	_b(g, 3, 0, 12, 4, 0, 13, Palette.CONCRETE_DARK)
	return g


## Broken column on a plinth, rebar out of the snapped top, a chunk at its foot.
static func _ruin_pillar() -> VoxelGrid:
	var g := VoxelGrid.new(10, 23, 10)
	_b(g, 1, 0, 1, 7, 1, 7, Palette.CONCRETE_DARK)
	_b(g, 2, 2, 2, 6, 17, 6, Palette.CONCRETE)
	_b(g, 2, 18, 2, 4, 19, 6, Palette.CONCRETE)
	_b(g, 2, 20, 2, 3, 20, 4, Palette.CONCRETE)
	_b(g, 1, 15, 1, 7, 15, 7, Palette.CONCRETE_DARK)
	_weather(g, 48)
	g.line(Vector3i(5, 18, 3), Vector3i(6, 22, 2), Palette.RUST)
	g.line(Vector3i(5, 18, 5), Vector3i(5, 21, 6), Palette.RUST)
	g.line(Vector3i(3, 21, 3), Vector3i(2, 22, 3), Palette.RUST_DARK)
	_b(g, 7, 0, 7, 9, 1, 9, Palette.CONCRETE)
	_p(g, 8, 2, 8, Palette.CONCRETE_DARK)
	return g
