class_name UnitModels
extends RefCounted
## Code-authored voxel units. Grid: x right (the unit's right hand is +x), y up,
## z index 0 = front (models face -Z). Proportions are exaggerated (big heads,
## weapons and shields) so units read at the default RTS camera height.

const TYPES := ["scavenger", "militia", "crossbow", "warden", "sentinel", "bone_rider", "war_rig"]


static func build(type: String) -> VoxelGrid:
	match type:
		"scavenger":
			return _scavenger()
		"militia":
			return _militia()
		"crossbow":
			return _crossbow()
		"warden":
			return _warden()
		"sentinel":
			return _sentinel()
		"bone_rider":
			return _bone_rider()
		"war_rig":
			return _war_rig()
	return null


## Inclusive box fill.
static func _b(g: VoxelGrid, x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, c: Color) -> void:
	g.fill(Vector3i(x0, y0, z0), Vector3i(x1, y1, z1), c)


static func _p(g: VoxelGrid, x: int, y: int, z: int, c: Color) -> void:
	g.set_v(Vector3i(x, y, z), c)


static func _ln(g: VoxelGrid, a: Vector3i, b: Vector3i, c: Color) -> void:
	g.line(a, b, c)


## Two legs (boots + trousers) at x = lx..lx+1 and rx..rx+1.
static func _legs(g: VoxelGrid, lx: int, rx: int, z0: int, top: int, col: Color, boot: Color) -> void:
	for x in [lx, rx]:
		_b(g, x, 1, z0 + 1, x + 1, top, z0 + 2, col)
		_b(g, x, 0, z0, x + 1, 0, z0 + 2, boot)  # toe pokes forward


static func _scavenger() -> VoxelGrid:
	var g := VoxelGrid.new(12, 15, 11)
	_legs(g, 3, 7, 4, 3, Palette.CANVAS, Palette.METAL_DARK)
	# tunic, belt, arms, hands
	_b(g, 2, 4, 4, 9, 7, 7, Palette.team(1.0))
	_b(g, 2, 4, 4, 9, 4, 7, Palette.RUST_DARK)
	_b(g, 1, 5, 4, 1, 7, 6, Palette.team(0.75))
	_b(g, 10, 5, 4, 10, 7, 6, Palette.team(0.75))
	_b(g, 1, 4, 4, 1, 4, 5, Palette.SKIN)
	_b(g, 10, 4, 4, 10, 4, 5, Palette.SKIN)
	# scrap wrench in the right hand
	_b(g, 10, 2, 3, 10, 3, 3, Palette.METAL)
	_b(g, 10, 1, 2, 10, 1, 4, Palette.METAL)
	# big head, eyes, cap with brim
	_b(g, 3, 8, 3, 8, 11, 7, Palette.SKIN)
	_p(g, 4, 9, 3, Palette.METAL_DARK)
	_p(g, 7, 9, 3, Palette.METAL_DARK)
	_b(g, 3, 11, 3, 8, 12, 7, Palette.team(0.6))
	_b(g, 3, 11, 2, 8, 11, 2, Palette.team(0.6))
	_b(g, 4, 13, 4, 7, 13, 6, Palette.team(0.6))
	# rust backpack, bedroll and a pipe sticking up
	_b(g, 2, 4, 8, 9, 9, 9, Palette.RUST)
	_b(g, 3, 9, 8, 8, 9, 9, Palette.RUST_DARK)
	_b(g, 2, 10, 8, 7, 10, 9, Palette.CANVAS)
	_ln(g, Vector3i(8, 10, 9), Vector3i(9, 14, 10), Palette.METAL)
	_p(g, 9, 14, 10, Palette.COPPER)
	return g


static func _militia() -> VoxelGrid:
	var g := VoxelGrid.new(15, 17, 13)
	_legs(g, 4, 9, 5, 4, Palette.team(0.45), Palette.METAL_DARK)
	# torso, belt, leather cross-strap
	_b(g, 3, 5, 5, 11, 9, 8, Palette.team(1.0))
	_b(g, 3, 5, 5, 11, 5, 8, Palette.WOOD_DARK)
	_ln(g, Vector3i(4, 9, 4), Vector3i(10, 6, 4), Palette.WOOD_DARK)
	# pauldrons
	_b(g, 2, 9, 5, 4, 10, 8, Palette.team(0.65))
	_b(g, 10, 9, 5, 12, 10, 8, Palette.team(0.65))
	# head, eyes, dark-team helmet with nose guard and neck guard
	_b(g, 4, 10, 5, 10, 13, 8, Palette.SKIN)
	_p(g, 5, 11, 5, Palette.METAL_DARK)
	_p(g, 9, 11, 5, Palette.METAL_DARK)
	_b(g, 3, 12, 4, 11, 14, 9, Palette.team(0.45))
	_b(g, 5, 15, 5, 9, 15, 8, Palette.team(0.45))
	_b(g, 6, 16, 6, 8, 16, 7, Palette.METAL)
	_b(g, 7, 10, 4, 7, 11, 4, Palette.team(0.45))
	_b(g, 4, 10, 9, 10, 11, 9, Palette.team(0.45))
	# big rectangular shield on the left, metal rim and boss
	_b(g, 1, 2, 3, 2, 12, 10, Palette.team(0.85))
	_b(g, 1, 2, 3, 2, 2, 10, Palette.METAL)
	_b(g, 1, 12, 3, 2, 12, 10, Palette.METAL)
	_b(g, 1, 2, 3, 2, 12, 3, Palette.METAL)
	_b(g, 1, 2, 10, 2, 12, 10, Palette.METAL)
	_b(g, 0, 6, 6, 0, 8, 7, Palette.METAL)
	# right arm, fist and a chunky cleaver raised forward
	_b(g, 12, 6, 5, 12, 9, 7, Palette.team(0.7))
	_b(g, 12, 5, 4, 13, 6, 5, Palette.SKIN)
	_b(g, 13, 6, 3, 13, 7, 3, Palette.WOOD)
	_b(g, 13, 8, 0, 14, 11, 2, Palette.METAL)
	_b(g, 13, 8, 2, 14, 8, 2, Palette.METAL_DARK)
	return g


static func _crossbow() -> VoxelGrid:
	var g := VoxelGrid.new(13, 16, 15)
	_legs(g, 4, 7, 8, 3, Palette.team(0.45), Palette.METAL_DARK)
	# robe skirt, torso, belt
	_b(g, 3, 3, 8, 9, 4, 11, Palette.team(0.8))
	_b(g, 3, 5, 8, 9, 9, 11, Palette.team(1.0))
	_b(g, 3, 5, 8, 9, 5, 11, Palette.WOOD_DARK)
	# cloak hanging down the back, mantle over the shoulders
	_b(g, 2, 2, 12, 10, 10, 12, Palette.team(0.6))
	_b(g, 2, 9, 8, 10, 10, 12, Palette.team(0.6))
	# hooded head: hood shell, recessed face, eyes, peak
	_b(g, 3, 10, 7, 9, 13, 12, Palette.team(0.6))
	g.clear(Vector3i(4, 10, 7), Vector3i(8, 11, 7))
	_b(g, 4, 10, 8, 8, 11, 8, Palette.SKIN)
	_p(g, 5, 11, 8, Palette.METAL_DARK)
	_p(g, 7, 11, 8, Palette.METAL_DARK)
	_b(g, 5, 14, 9, 7, 14, 11, Palette.team(0.6))
	# quiver of bolts on the back
	_b(g, 8, 6, 13, 9, 12, 14, Palette.RUST_DARK)
	_b(g, 8, 13, 13, 9, 13, 14, Palette.BONE)
	# arms reaching forward to the crossbow
	_b(g, 2, 6, 5, 2, 7, 9, Palette.team(0.8))
	_b(g, 10, 6, 5, 10, 7, 9, Palette.team(0.8))
	_b(g, 3, 6, 4, 4, 6, 5, Palette.SKIN)
	_b(g, 8, 6, 4, 9, 6, 5, Palette.SKIN)
	# crossbow held forward: stock, wide steel prod swept back, string, bolt
	_b(g, 5, 6, 1, 7, 7, 7, Palette.WOOD)
	_b(g, 0, 7, 2, 12, 7, 2, Palette.METAL_DARK)
	_b(g, 0, 7, 3, 0, 7, 4, Palette.METAL_DARK)
	_b(g, 12, 7, 3, 12, 7, 4, Palette.METAL_DARK)
	_b(g, 1, 7, 4, 4, 7, 4, Palette.BONE)
	_b(g, 8, 7, 4, 11, 7, 4, Palette.BONE)
	_b(g, 6, 8, 1, 6, 8, 5, Palette.WOOD_DARK)
	_p(g, 6, 8, 0, Palette.METAL)
	_p(g, 6, 7, 0, Palette.METAL)
	return g


static func _warden() -> VoxelGrid:
	var g := VoxelGrid.new(15, 19, 13)
	_legs(g, 4, 9, 5, 4, Palette.STONE, Palette.METAL_DARK)
	# tasset skirt, stone cuirass, gold tabard
	_b(g, 3, 4, 5, 11, 5, 8, Palette.team(0.6))
	_b(g, 3, 6, 5, 11, 10, 8, Palette.STONE)
	_b(g, 3, 6, 5, 11, 6, 8, Palette.STONE.darkened(0.2))
	_b(g, 5, 3, 4, 9, 9, 4, Palette.team(1.0))
	_b(g, 5, 3, 4, 9, 3, 4, Palette.team(0.6))
	# gold pauldrons
	_b(g, 2, 9, 5, 4, 11, 8, Palette.team(0.8))
	_b(g, 10, 9, 5, 12, 11, 8, Palette.team(0.8))
	# gold great helm with a T visor and a tall crest
	_b(g, 4, 11, 4, 10, 15, 9, Palette.team(1.0))
	_b(g, 5, 13, 4, 9, 13, 4, Palette.METAL_DARK)
	_b(g, 7, 11, 4, 7, 12, 4, Palette.METAL_DARK)
	# swept horsehair crest: rises from the brow, peaks, trails down the back
	_b(g, 6, 16, 4, 8, 16, 10, Palette.RUST_DARK)
	_b(g, 6, 17, 5, 8, 17, 9, Palette.RUST_DARK)
	_b(g, 7, 18, 6, 7, 18, 8, Palette.RUST_DARK)
	_b(g, 6, 12, 10, 8, 15, 10, Palette.RUST_DARK)
	# tall tower shield on the left: stone with a gold border and stripe
	_b(g, 0, 1, 2, 1, 14, 9, Palette.team(0.85))
	_b(g, 0, 2, 3, 0, 13, 8, Palette.STONE)
	_b(g, 0, 4, 5, 0, 11, 6, Palette.team(1.0))
	_b(g, 2, 7, 5, 2, 9, 7, Palette.STONE)
	# right arm, gauntlet, spear angled forward
	_b(g, 12, 7, 5, 12, 10, 7, Palette.STONE)
	_b(g, 12, 6, 4, 13, 7, 5, Palette.METAL)
	_ln(g, Vector3i(13, 1, 10), Vector3i(13, 12, 1), Palette.WOOD)
	_b(g, 13, 13, 0, 13, 15, 0, Palette.METAL)
	_b(g, 13, 12, 0, 14, 13, 1, Palette.METAL)
	return g


static func _sentinel() -> VoxelGrid:
	var g := VoxelGrid.new(15, 17, 14)
	_legs(g, 4, 9, 6, 4, Palette.STONE, Palette.METAL_DARK)
	# stone body, belt, gold sash
	_b(g, 4, 5, 6, 10, 10, 9, Palette.STONE)
	_b(g, 4, 5, 6, 10, 5, 9, Palette.WOOD_DARK)
	_ln(g, Vector3i(5, 10, 5), Vector3i(9, 6, 5), Palette.team(0.8))
	_ln(g, Vector3i(6, 10, 5), Vector3i(10, 6, 5), Palette.team(0.8))
	# long gold cape and mantle
	_b(g, 3, 1, 10, 11, 11, 11, Palette.team(0.7))
	_b(g, 3, 10, 6, 11, 11, 11, Palette.team(0.85))
	# hooded head with recessed face and peak
	_b(g, 4, 11, 5, 10, 14, 10, Palette.team(1.0))
	g.clear(Vector3i(5, 11, 5), Vector3i(9, 12, 5))
	_b(g, 5, 11, 6, 9, 12, 6, Palette.SKIN)
	_p(g, 6, 12, 6, Palette.METAL_DARK)
	_p(g, 8, 12, 6, Palette.METAL_DARK)
	_b(g, 6, 15, 7, 8, 15, 9, Palette.team(1.0))
	_b(g, 7, 16, 8, 7, 16, 9, Palette.team(1.0))
	# long gold bow held out front on the left, bowing forward
	for y in range(1, 16):
		var t := float(y - 8) / 7.0
		_b(g, 1, y, 1 + roundi(t * t * 3.0), 2, y, 1 + roundi(t * t * 3.0), Palette.GOLD)
	_b(g, 1, 7, 1, 2, 9, 1, Palette.WOOD_DARK)
	_b(g, 2, 2, 4, 2, 14, 4, Palette.BONE)
	_b(g, 2, 8, 2, 2, 8, 5, Palette.WOOD)
	_p(g, 2, 8, 0, Palette.METAL)
	# arms: left out to the grip, right drawing the string
	_b(g, 3, 8, 2, 3, 9, 6, Palette.STONE)
	_b(g, 3, 8, 1, 3, 9, 1, Palette.SKIN)
	_b(g, 11, 8, 6, 11, 10, 8, Palette.STONE)
	_b(g, 10, 8, 5, 11, 8, 5, Palette.SKIN)
	return g


static func _bone_rider() -> VoxelGrid:
	var g := VoxelGrid.new(16, 23, 26)
	# beast legs and hooves
	for x in [4, 10]:
		for z in [8, 17]:
			_b(g, x, 1, z, x + 1, 5, z + 1, Palette.HIDE)
			_b(g, x, 0, z, x + 1, 0, z + 1, Palette.WOOD_DARK)
	# body, shoulder hump, neck
	_b(g, 3, 5, 7, 12, 10, 19, Palette.HIDE)
	_b(g, 4, 11, 7, 11, 11, 10, Palette.HIDE)
	_b(g, 5, 8, 4, 10, 12, 8, Palette.HIDE)
	# bone skull with snout, sockets and nostrils
	_b(g, 4, 10, 0, 11, 14, 4, Palette.BONE)
	_b(g, 5, 7, 0, 10, 9, 2, Palette.BONE)
	_b(g, 5, 8, 0, 10, 8, 0, Palette.METAL_DARK)
	_b(g, 5, 12, 0, 6, 13, 0, Palette.METAL_DARK)
	_b(g, 9, 12, 0, 10, 13, 0, Palette.METAL_DARK)
	_b(g, 4, 12, 1, 4, 12, 2, Palette.METAL_DARK)
	_b(g, 11, 12, 1, 11, 12, 2, Palette.METAL_DARK)
	# curved horns sweeping out, up and back (left built, then mirrored)
	for o in [0, 1]:
		_ln(g, Vector3i(4, 14, 2 + o), Vector3i(1, 16, 2 + o), Palette.BONE)
		_ln(g, Vector3i(1, 16, 2 + o), Vector3i(0, 18, 4 + o), Palette.BONE)
		_ln(g, Vector3i(0, 18, 4 + o), Vector3i(1, 20, 6 + o), Palette.BONE)
	_mirror_part(g, 0, 4, 14, 21, 0, 8)
	# tail
	_ln(g, Vector3i(7, 9, 20), Vector3i(7, 5, 24), Palette.HIDE)
	_ln(g, Vector3i(8, 9, 20), Vector3i(8, 5, 24), Palette.HIDE)
	_b(g, 7, 4, 24, 8, 5, 25, Palette.BONE)
	# team saddle cloth draped over the back with a dark fringe; chest strap
	_b(g, 2, 7, 9, 13, 11, 17, Palette.team(0.85))
	_b(g, 2, 7, 9, 2, 7, 17, Palette.team(0.5))
	_b(g, 13, 7, 9, 13, 7, 17, Palette.team(0.5))
	_b(g, 3, 6, 6, 12, 7, 6, Palette.team(0.6))
	# rider: legs astride, torso, arms, head, cap
	_b(g, 2, 8, 12, 3, 11, 13, Palette.team(0.5))
	_b(g, 12, 8, 12, 13, 11, 13, Palette.team(0.5))
	_b(g, 2, 8, 11, 3, 8, 13, Palette.METAL_DARK)
	_b(g, 12, 8, 11, 13, 8, 13, Palette.METAL_DARK)
	_b(g, 5, 12, 11, 10, 16, 14, Palette.team(1.0))
	_b(g, 5, 12, 11, 10, 12, 14, Palette.WOOD_DARK)
	_b(g, 4, 13, 10, 4, 15, 13, Palette.team(0.7))
	_b(g, 11, 13, 11, 11, 16, 13, Palette.team(0.7))
	_b(g, 4, 13, 9, 4, 13, 9, Palette.SKIN)
	_b(g, 5, 17, 11, 10, 19, 14, Palette.SKIN)
	_p(g, 6, 18, 11, Palette.METAL_DARK)
	_p(g, 9, 18, 11, Palette.METAL_DARK)
	_b(g, 5, 19, 11, 10, 20, 14, Palette.team(0.5))
	_b(g, 5, 19, 10, 10, 19, 10, Palette.team(0.5))
	_b(g, 7, 21, 12, 8, 22, 13, Palette.BONE)
	# bone lance couched under the right arm, reaching past the skull
	_b(g, 12, 13, 11, 12, 14, 12, Palette.SKIN)
	_ln(g, Vector3i(12, 13, 19), Vector3i(12, 15, 3), Palette.WOOD_DARK)
	_b(g, 12, 15, 0, 13, 16, 2, Palette.BONE)
	return g


## Mirrors the x < size.x/2 half of a sub-box (inclusive y/z ranges, x from x0)
## onto the right half, leaving the rest of the grid untouched.
static func _mirror_part(g: VoxelGrid, x0: int, x1: int, y0: int, y1: int, z0: int, z1: int) -> void:
	for z in range(z0, z1 + 1):
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var c: Variant = g.get_v(Vector3i(x, y, z))
				if c != null:
					g.set_v(Vector3i(g.size.x - 1 - x, y, z), c)


static func _war_rig() -> VoxelGrid:
	var g := VoxelGrid.new(16, 15, 21)
	# left half, mirrored below: tracks, wheels, fender, hull, cab, deck, blade
	_b(g, 0, 0, 3, 3, 3, 18, Palette.METAL_DARK)
	g.clear(Vector3i(0, 0, 3), Vector3i(3, 0, 3))
	g.clear(Vector3i(0, 0, 18), Vector3i(3, 0, 18))
	for z in [4, 8, 12, 16]:
		_b(g, 0, 1, z, 0, 2, z + 1, Palette.METAL)
	for z in range(4, 18, 2):
		_p(g, 1, 0, z, Palette.ASPHALT)
	_b(g, 0, 4, 2, 4, 4, 19, Palette.team(0.55))
	_b(g, 4, 2, 3, 7, 7, 18, Palette.team(1.0))
	_b(g, 4, 7, 3, 7, 7, 18, Palette.team(0.75))
	_b(g, 4, 6, 3, 7, 7, 3, Palette.team(0.6))
	_p(g, 5, 5, 2, Palette.GLASS)
	_b(g, 5, 8, 6, 7, 12, 11, Palette.team(0.85))
	_b(g, 6, 10, 6, 7, 11, 6, Palette.METAL_DARK)
	_b(g, 4, 13, 5, 7, 13, 12, Palette.team(0.6))
	_b(g, 6, 14, 8, 7, 14, 9, Palette.METAL)
	_b(g, 4, 8, 13, 7, 9, 18, Palette.RUST)
	_b(g, 5, 10, 14, 6, 10, 16, Palette.RUST_DARK)
	# angled ram blade with dark teeth, braced to the hull
	_b(g, 0, 0, 0, 7, 2, 0, Palette.METAL)
	_b(g, 0, 2, 1, 7, 4, 1, Palette.METAL)
	_b(g, 0, 4, 2, 7, 6, 2, Palette.METAL)
	for x in range(0, 8, 2):
		_p(g, x, 0, 0, Palette.METAL_DARK)
	_b(g, 5, 2, 2, 5, 3, 2, Palette.METAL_DARK)
	g.mirror_x()
	# exhaust stack (right rear) with a glowing tip, and a fuel drum on the left
	_b(g, 10, 8, 15, 11, 13, 16, Palette.METAL_DARK)
	_b(g, 10, 14, 15, 11, 14, 16, Palette.EMBER)
	_b(g, 3, 8, 14, 4, 10, 16, Palette.COPPER)
	return g
