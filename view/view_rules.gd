class_name ViewRules
extends RefCounted
## Pure presentation rules (no Node APIs) so they can be unit-tested headless.

const FOG_VISIBLE := 255
const FOG_EXPLORED := 128
const FOG_UNEXPLORED := 0


## Own entities always; enemy units only on currently visible tiles; enemy (and
## neutral) buildings and resources once any of their tiles has been explored.
static func entity_visible_to(world: World, player: int, e: Entity) -> bool:
	if e.owner == player:
		return true
	if e.kind == "unit":
		return world.is_visible(player, Fx.to_tile(e.pos))
	var size := maxi(e.footprint, 1)
	for dy in size:
		for dx in size:
			if world.is_explored(player, e.tile + Vector2i(dx, dy)):
				return true
	return false


## Fog texel value for tile t: 255 visible, 128 explored, 0 unexplored.
static func fog_value(world: World, player: int, t: Vector2i) -> int:
	if world.is_visible(player, t):
		return FOG_VISIBLE
	if world.is_explored(player, t):
		return FOG_EXPLORED
	return FOG_UNEXPLORED


## Selected entities, or damaged non-resources. Never enclaves (invulnerable).
static func show_health_bar(e: Entity, selected: bool) -> bool:
	if e.kind == "building" and Defs.building_def(e.type).get("invulnerable", false):
		return false
	if selected:
		return true
	return e.kind != "resource" and e.hp < e.max_hp


## Fills out (resized to size*size, row-major y*size+x) with fog_value for every
## tile. Reads the raw grids directly; equivalent to fog_value per tile.
static func fog_bytes(world: World, player: int, out: PackedByteArray) -> void:
	var n := world.map.size * world.map.size
	if out.size() != n:
		out.resize(n)
	if player < 0 or player >= world.visible.size():
		out.fill(FOG_UNEXPLORED)
		return
	var vis: PackedByteArray = world.visible[player]
	var ex: PackedByteArray = world.explored[player]
	for i in n:
		if vis[i] == 1:
			out[i] = FOG_VISIBLE
		elif ex[i] == 1:
			out[i] = FOG_EXPLORED
		else:
			out[i] = FOG_UNEXPLORED



## Capture progress of an enclave as 0..1 (0 for anything else).
static func capture_ratio(e: Entity) -> float:
	if e.kind != "building" or not Defs.building_def(e.type).get("enclave", false):
		return 0.0
	return clampf(float(e.capture_progress) / float(Defs.CAPTURE_TICKS), 0.0, 1.0)


## Capture bar over an enclave: progress > 0 and the player owns it or can currently
## see one of its tiles (no capture news from explored-but-fogged ground).
static func show_capture_bar(world: World, player: int, e: Entity) -> bool:
	if capture_ratio(e) <= 0.0:
		return false
	if e.owner == player and player >= 0:
		return true
	var size := maxi(e.footprint, 1)
	for dy in size:
		for dx in size:
			if world.is_visible(player, e.tile + Vector2i(dx, dy)):
				return true
	return false
