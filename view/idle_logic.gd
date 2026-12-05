class_name IdleLogic
extends RefCounted
## Idle worker queries for the HUD button and the Period hotkey. Pure.


## Ascending ids of `player`'s builder units that are idle: no order, no path, no
## path request in flight.
static func idle_workers(world: World, player: int) -> Array:
	var out: Array = []
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind != "unit" or e.owner != player:
			continue
		if not Defs.unit_def(e.type).get("builder", false):
			continue
		if e.order == "idle" and e.path.is_empty() and not e.path_pending:
			out.append(id)
	return out


## First id in the ascending `ids` greater than `current`, wrapping to the first;
## -1 when `ids` is empty.
static func next_after(ids: Array, current: int) -> int:
	if ids.is_empty():
		return -1
	for id in ids:
		if id > current:
			return id
	return ids[0]
