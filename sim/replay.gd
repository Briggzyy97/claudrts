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
	sched[600] = [_gather_nearest(world, 1, hubs[1], [scavs[1][2]], "fuel_well")]
	# The builder is the second scavenger: the tick-300 move reassigns the first one.
	var spot := _shelter_spot(world, hubs[0])
	if spot.x >= 0:
		sched[100] = [Commands.build(0, [scavs[0][1]], "shelter", spot)]
	sched[900] = [Commands.train(0, hubs[0].id, "scavenger")]
	sched[1200] = [Commands.research(0, hubs[0].id, "salvage_tools")]
	sched[1500] = [Commands.attack(1, [scavs[1][0]], hubs[0].id)]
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


## First shelter tile t, scanning row-major over hub.tile + (4,0)..(9,5), whose 2x2
## footprint is OPEN/RUBBLE, unblocked, free of units, and within 6 tiles (dx*dx+dy*dy <= 36)
## of the hub's centre tile from every footprint tile, i.e. inside the hub's initial sight.
## This stands in for World.can_place, which needs explored tiles; the caller's world is
## still at tick 0 with fog unrevealed and must not be mutated. (-1, -1) if none.
static func _shelter_spot(world: World, hub: Entity) -> Vector2i:
	var centre := Fx.to_tile(hub.pos)
	var unit_tiles := {}
	for id in world.sorted_ids():
		var e: Entity = world.get_entity(id)
		if e.kind == "unit":
			unit_tiles[e.tile] = true
	for dy in range(0, 6):
		for dx in range(4, 10):
			var t := hub.tile + Vector2i(dx, dy)
			var ok := true
			for fy in 2:
				for fx in 2:
					var c := t + Vector2i(fx, fy)
					var d := c - centre
					if d.x * d.x + d.y * d.y > 36 or not world.map.is_passable(c) or unit_tiles.has(c):
						ok = false
			if ok:
				return t
	return Vector2i(-1, -1)
