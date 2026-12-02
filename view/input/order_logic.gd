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


## Entity under/near a ground point (tiles, float). -1 if none.
## `kinds` (e.g. ["unit"]) restricts entity kinds (empty = any); `owner` restricts the
## owner (-2 = any). An entity whose tile / footprint contains the point beats one that
## is merely within `radius_milli`; then nearer wins; then lower id.
static func entity_at(world: World, ground: Vector2, radius_milli: int = 700, kinds: Array = [], owner: int = -2) -> int:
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


## Right-click pick: a resource (within its tile or radius) first, else any entity.
static func right_click_target(world: World, ground: Vector2) -> int:
	var res := entity_at(world, ground, 700, ["resource"])
	if res >= 0:
		return res
	return entity_at(world, ground)


static func order_for_right_click(world: World, player: int, unit_ids: Array, clicked_id: int, tile: Vector2i) -> Dictionary:
	if unit_ids.is_empty():
		return {}
	var clicked: Entity = world.get_entity(clicked_id) if clicked_id >= 0 else null
	if clicked != null and clicked.kind == "resource":
		return Commands.gather(player, unit_ids, clicked_id)
	return Commands.move(player, unit_ids, tile)
