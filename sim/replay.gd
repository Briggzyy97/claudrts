class_name Replay
extends RefCounted


static func run(seed: int, schedule: Dictionary, ticks: int) -> int:
	var world := MatchSetup.create(seed)
	for t in ticks:
		world.step(schedule.get(t, []))
	return world.state_hash()


# Deterministic schedule for tests; does not mutate `world`.
static func sample_schedule(world: World) -> Dictionary:
	var sched := {}
	var hubs := {}
	var scavs := {0: [], 1: []}
	for id in world.sorted_ids():
		var e: Entity = world.get_entity(id)
		if e.kind == "building" and e.type == "hub" and not hubs.has(e.owner):
			hubs[e.owner] = e
		elif e.kind == "unit" and e.type == "scavenger" and scavs.has(e.owner):
			scavs[e.owner].append(id)
	sched[0] = [
		_gather_nearest(world, 0, hubs[0], scavs[0], "scrap_heap"),
		_gather_nearest(world, 1, hubs[1], scavs[1], "food_crop"),
	]
	var centre := Vector2i(world.map.size / 2, world.map.size / 2)
	sched[300] = [Commands.move(0, [scavs[0][0]], centre)]
	sched[600] = [_gather_nearest(world, 1, hubs[1], scavs[1], "fuel_well")]
	return sched


static func _gather_nearest(world: World, player: int, hub: Entity, unit_ids: Array, type: String) -> Dictionary:
	var best_id := -1
	var best_d := 0
	for id in world.sorted_ids():
		var e: Entity = world.get_entity(id)
		if e.kind != "resource" or e.type != type:
			continue
		var d := Fx.dist(hub.pos, e.pos)
		if best_id == -1 or d < best_d:
			best_id = id
			best_d = d
	return Commands.gather(player, unit_ids, best_id)
