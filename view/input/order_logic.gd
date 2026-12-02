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
static func entity_at(world: World, ground: Vector2, radius_milli: int = 700) -> int:
	var g := Vector2i(int(round(ground.x * Fx.SCALE)), int(round(ground.y * Fx.SCALE)))
	var best := -1
	var best_d := 0
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		var d: int
		if e.kind == "building":
			var lo := e.tile * Fx.SCALE
			var hi := (e.tile + Vector2i(e.footprint, e.footprint)) * Fx.SCALE
			if g.x >= lo.x and g.x < hi.x and g.y >= lo.y and g.y < hi.y:
				d = 0
			else:
				continue
		else:
			d = Fx.dist(g, e.pos)
			if d > radius_milli:
				continue
		if best == -1 or d < best_d:
			best = id
			best_d = d
	return best


static func order_for_right_click(world: World, player: int, unit_ids: Array, clicked_id: int, tile: Vector2i) -> Dictionary:
	if unit_ids.is_empty():
		return {}
	var clicked: Entity = world.get_entity(clicked_id) if clicked_id >= 0 else null
	if clicked != null and clicked.kind == "resource":
		return Commands.gather(player, unit_ids, clicked_id)
	return Commands.move(player, unit_ids, tile)
