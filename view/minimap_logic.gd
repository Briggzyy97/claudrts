class_name MinimapLogic
extends RefCounted
## Pure minimap rules (no Node APIs): tile <-> minimap pixel transform, terrain x fog
## cell colours, the entity dot list and the camera view outline.
## Tile space is the ground plane in tiles (float): tile (x, y) covers [x, x+1) x [y, y+1),
## the same as the world's xz (EntityView.to_world / SelectionController.ground_at).

const EXPLORED_BRIGHTNESS := 0.45
const ENCLAVE_COLOR := Color("#e8b34a")  # neutral enclaves (UiStyle.ACCENT gold)
const NEUTRAL_UNIT_COLOR := Color("#c99a3c")  # visible enclave guards
const RESOURCE_COLOR := Color("#d9cfae")  # small neutral dots
const UNIT_SIZE := 3
const RESOURCE_SIZE := 2
const ENCLAVE_SIZE := 7

const TERRAIN_COLORS := {
	GameMap.OPEN: Color("#6f8f3e"),  # mid grass (TerrainLogic.GRASS)
	GameMap.RUBBLE: Color("#9a8a6c"),
	GameMap.WATER: Color("#2f7d8f"),  # MapView.COL_WATER
	GameMap.RUIN: Color("#5d5b56"),  # tall ruins read darker than open ground
}


static func to_px(tile: Vector2, map_size: int, px: int) -> Vector2:
	return tile * float(px) / float(map_size)


## Minimap pixel -> ground point in tiles, clamped onto the map.
static func to_tile(px_point: Vector2, map_size: int, px: int) -> Vector2:
	var t := px_point * float(map_size) / float(px)
	return Vector2(clampf(t.x, 0.0, map_size), clampf(t.y, 0.0, map_size))


static func terrain_color(terrain: int) -> Color:
	return TERRAIN_COLORS.get(terrain, TERRAIN_COLORS[GameMap.OPEN])


## Base colour shaded by a ViewRules fog value (visible full, explored dimmed, else black).
static func shade(base: Color, fog: int) -> Color:
	if fog == ViewRules.FOG_VISIBLE:
		return base
	if fog == ViewRules.FOG_EXPLORED:
		return Color(base.r * EXPLORED_BRIGHTNESS, base.g * EXPLORED_BRIGHTNESS, base.b * EXPLORED_BRIGHTNESS)
	return Color(0, 0, 0)


static func cell_color(world: World, player: int, tile: Vector2i) -> Color:
	return shade(terrain_color(world.map.get_terrain(tile)), ViewRules.fog_value(world, player, tile))


static func team_color(owner: int) -> Color:
	if owner >= 0 and owner < UiStyle.TEAM_COLORS.size():
		return UiStyle.TEAM_COLORS[owner]
	return Color(0.8, 0.8, 0.8)


## Dots the player may see, drawn in order: resources, buildings, units.
## Each is {pos: Vector2 (tiles), color: Color, size: int (px)}.
static func dots(world: World, player: int) -> Array:
	var res: Array = []
	var blds: Array = []
	var units: Array = []
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if not ViewRules.entity_visible_to(world, player, e):
			continue
		var pos := Vector2(e.pos) / 1000.0
		match e.kind:
			"resource":
				res.append({"pos": pos, "color": RESOURCE_COLOR, "size": RESOURCE_SIZE})
			"building":
				var enclave := OrderLogic.is_enclave(e)
				var col := ENCLAVE_COLOR if enclave and e.owner < 0 else team_color(e.owner)
				var size := ENCLAVE_SIZE if enclave else clampi(e.footprint * 2, 3, 6)
				blds.append({"pos": pos, "color": col, "size": size})
			"unit":
				var ucol := NEUTRAL_UNIT_COLOR if e.owner < 0 else team_color(e.owner)
				units.append({"pos": pos, "color": ucol, "size": UNIT_SIZE})
	return res + blds + units


## Camera view outline from the ground hits of the four screen corners (Vector3, or
## null if a ray missed): a closed polyline in tiles, or empty if any corner missed.
static func camera_quad(ground_points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in ground_points:
		if p == null:
			return PackedVector2Array()
		out.append(Vector2(p.x, p.z))
	if not out.is_empty():
		out.append(out[0])
	return out
