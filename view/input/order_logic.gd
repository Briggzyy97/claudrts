class_name OrderLogic
extends RefCounted
## Pure selection / order helpers. No Node APIs; floats only at the view boundary.


## Ids (ascending) of `player`'s units whose projected screen point lies in `rect`.
static func units_in_rect(world: World, player: int, rect: Rect2, project: Callable) -> Array:
	var out: Array = []
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind != "unit" or e.owner != player:
			continue
		var sp: Vector2 = project.call(Vector3(e.pos.x / 1000.0, 0.0, e.pos.y / 1000.0))
		if rect.has_point(sp):
			out.append(id)
	return out


## Box select: own units inside `rect`; if none, own buildings inside it of the same
## type as the lowest-id one (a selection never mixes kinds or building types).
static func box_pick(world: World, player: int, rect: Rect2, project: Callable) -> Array:
	var units := units_in_rect(world, player, rect, project)
	if not units.is_empty():
		return units
	var out: Array = []
	var type := ""
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind != "building" or e.owner != player or (type != "" and e.type != type):
			continue
		if rect.has_point(project.call(Vector3(e.pos.x / 1000.0, 0.0, e.pos.y / 1000.0))):
			type = e.type
			out.append(id)
	return out


## Double-click: `player`'s own entities of the same kind and type as `id` whose centre
## projects inside `rect` (the screen). [] if `id` isn't an own unit or building.
static func same_type_in_rect(world: World, player: int, id: int, rect: Rect2, project: Callable) -> Array:
	var ref := world.get_entity(id)
	if ref == null or ref.owner != player or ref.kind == "resource":
		return []
	var out: Array = []
	for oid in world.sorted_ids():
		var e: Entity = world.entities[oid]
		if e.owner != player or e.kind != ref.kind or e.type != ref.type:
			continue
		if oid == id or rect.has_point(project.call(Vector3(e.pos.x / 1000.0, 0.0, e.pos.y / 1000.0))):
			out.append(oid)
	return out


## Right-click with buildings selected: one rally command per building that trains.
static func rally_commands(world: World, player: int, selection: Array, tile: Vector2i) -> Array:
	var out: Array = []
	for id in selection:
		var b := world.get_entity(id)
		if b != null and b.kind == "building" and b.owner == player and not Defs.building_def(b.type).get("trains", []).is_empty():
			out.append(Commands.rally(player, id, tile))
	return out


## Entity under/near a ground point (tiles, float). -1 if none.
## `kinds` (e.g. ["unit"]) restricts entity kinds (empty = any); `owner` restricts the
## owner (-2 = any). An entity whose tile / footprint contains the point beats one that
## is merely within `radius_milli`; then nearer wins; then lower id.
## `viewer` >= 0 skips entities that player cannot see (ViewRules.entity_visible_to).
static func entity_at(world: World, ground: Vector2, radius_milli: int = 700, kinds: Array = [], owner: int = -2, viewer: int = -1) -> int:
	var g := Vector2i(int(round(ground.x * Fx.SCALE)), int(round(ground.y * Fx.SCALE)))
	var best := -1
	var best_in := false
	var best_d := 0
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if not kinds.is_empty() and not kinds.has(e.kind):
			continue
		if owner != -2 and e.owner != owner:
			continue
		if viewer >= 0 and not ViewRules.entity_visible_to(world, viewer, e):
			continue
		var cell := Fx.to_tile(e.pos) if e.kind == "unit" else e.tile
		var f := maxi(e.footprint, 1)
		var lo := cell * Fx.SCALE
		var hi := (cell + Vector2i(f, f)) * Fx.SCALE
		var inside := g.x >= lo.x and g.x < hi.x and g.y >= lo.y and g.y < hi.y
		var d := Fx.dist(g, e.pos)
		if e.kind == "building":
			if not inside:
				continue
			d = 0
		elif not inside and d > radius_milli:
			continue
		if best == -1 or (inside and not best_in) or (inside == best_in and d < best_d):
			best = id
			best_in = inside
			best_d = d
	return best


## Left-click pick: only `player`'s own units.
static func left_click_unit(world: World, player: int, ground: Vector2) -> int:
	return entity_at(world, ground, 700, ["unit"], player)


## Left-click pick: `player`'s own unit or building (a click inside a building's
## footprint picks the building); failing that, an enclave of any owner the player
## can see (a read-only info selection when it isn't theirs).
static func left_click_pick(world: World, player: int, ground: Vector2) -> int:
	var own := entity_at(world, ground, 700, ["unit", "building"], player, player)
	if own >= 0:
		return own
	var b := entity_at(world, ground, 700, ["building"], -2, player)
	if b >= 0 and is_enclave(world.get_entity(b)):
		return b
	return -1


static func is_enclave(e: Entity) -> bool:
	return e != null and e.kind == "building" and bool(Defs.building_def(e.type).get("enclave", false))


## New selection after picking `picked` ids. A selection is either own units or own
## buildings of one type: shift-adding a same-type building extends it; any other
## building replaces the selection; units replace buildings and vice versa.
static func merge_selection(world: World, current: Array, picked: Array, additive: bool) -> Array:
	if not additive or picked.is_empty():
		return picked.duplicate()
	var first := world.get_entity(picked[0])
	if first == null:
		return picked.duplicate()
	if first.kind == "building":
		# Shift-click adds buildings of the same type; anything else replaces.
		var cur := world.get_entity(current[0]) if not current.is_empty() else null
		if cur == null or cur.kind != "building" or cur.type != first.type or cur.owner != first.owner:
			return picked.duplicate()
		var merged: Array = current.duplicate()
		for id in picked:
			if not merged.has(id):
				merged.append(id)
		merged.sort()
		return merged
	var out: Array = []
	for id in current:
		var e := world.get_entity(id)
		if e != null and e.kind == "unit":
			out.append(id)
	for id in picked:
		if not out.has(id):
			out.append(id)
	out.sort()
	return out


## Right-click pick: a resource (within its tile or radius) first, else any entity.
## With `viewer` >= 0, entities hidden from that player by fog are ignored.
static func right_click_target(world: World, ground: Vector2, viewer: int = -1) -> int:
	var res := entity_at(world, ground, 700, ["resource"], -2, viewer)
	if res >= 0:
		return res
	return entity_at(world, ground, 700, [], -2, viewer)


## Orders for a right-click: usually one command. `selection` is own units, or a single own
## building. Clicking an own station with the Rail Link active splits the selection: units
## that can board get a `rail` command, the rest the normal move/assist order.
static func order_for_right_click(world: World, player: int, selection: Array, clicked_id: int, tile: Vector2i) -> Array:
	if selection.is_empty():
		return []
	var first := world.get_entity(selection[0])
	if first != null and first.kind == "building":
		if selection.size() == 1 and first.owner == player and not Defs.building_def(first.type).get("trains", []).is_empty():
			return [Commands.rally(player, first.id, tile)]
		return []
	var clicked: Entity = world.get_entity(clicked_id) if clicked_id >= 0 else null
	var boarders := rail_boarders(world, player, selection, clicked)
	if boarders.is_empty():
		return [_unit_order(world, player, selection, clicked, clicked_id, tile)]
	var out: Array = [Commands.rail(player, boarders, clicked_id)]
	var rest: Array = selection.filter(func(id): return not boarders.has(id))
	if not rest.is_empty():
		out.append(_unit_order(world, player, rest, clicked, clicked_id, tile))
	return out


## Attack / gather / assist / move for a selection of units.
static func _unit_order(world: World, player: int, selection: Array, clicked: Entity, clicked_id: int, tile: Vector2i) -> Dictionary:
	var has_builder := false
	for id in selection:
		var u := world.get_entity(id)
		if u != null and u.kind == "unit" and Defs.unit_def(u.type).get("builder", false):
			has_builder = true
	if clicked != null:
		if Combat.hostile(player, clicked):  # enemies and guards; never enclaves
			return Commands.attack(player, selection, clicked_id)
		if has_builder:
			if clicked.kind == "resource":
				return Commands.gather(player, selection, clicked_id)
			if clicked.kind == "building" and clicked.owner == player:
				if not clicked.complete:
					return Commands.assist(player, selection, clicked_id)
				if clicked.type == "farm":
					return Commands.gather(player, selection, clicked_id)
	return Commands.move(player, selection, tile)


## Rail Link right-click: `clicked` is an own station (complete Hub or enclave) and the
## player's Rail Link is active and off cooldown. Returns the selected own units standing
## within RAIL_RANGE of a *different* own station (selection order); [] if none can board.
## Mirrors World._cmd_rail's checks.
static func rail_boarders(world: World, player: int, selection: Array, clicked: Entity) -> Array:
	var out: Array = []
	if clicked == null or clicked.owner != player or not is_rail_station(clicked):
		return out
	if not world.has_research(player, "trait_rail_clan") or world.tick < world.rail_ready_at[player]:
		return out
	var stations: Array = []
	for id in world.sorted_ids():
		var b: Entity = world.entities[id]
		if b.id != clicked.id and b.owner == player and is_rail_station(b):
			stations.append(b)
	for id in selection:
		var u := world.get_entity(id)
		if u == null or u.kind != "unit" or u.owner != player:
			continue
		for st: Entity in stations:
			if tiles_to_footprint(u.tile, st) <= Defs.RAIL_RANGE:
				out.append(id)
				break
	return out


static func is_rail_station(b: Entity) -> bool:
	return b.kind == "building" and b.complete and (b.type == "hub" or is_enclave(b))


## Chebyshev distance (tiles) from tile `t` to building `b`'s footprint (0 inside).
static func tiles_to_footprint(t: Vector2i, b: Entity) -> int:
	var f := maxi(b.footprint, 1)
	var dx := maxi(maxi(b.tile.x - t.x, t.x - (b.tile.x + f - 1)), 0)
	var dy := maxi(maxi(b.tile.y - t.y, t.y - (b.tile.y + f - 1)), 0)
	return maxi(dx, dy)


## T-mode left-click: an attack_move command for the selected own units to `tile`.
## Empty when the selection holds no own unit.
static func attack_move_commands(world: World, player: int, selection: Array, tile: Vector2i) -> Array:
	var ids: Array = world.owned_units(player, selection)
	if ids.is_empty():
		return []
	return [Commands.attack_move(player, ids, tile)]


## True when the selection holds at least one of the player's military units (T mode).
static func has_own_military(world: World, player: int, selection: Array) -> bool:
	for id: int in world.owned_units(player, selection):
		if Defs.unit_def(world.get_entity(id).type).get("military", false):
			return true
	return false
