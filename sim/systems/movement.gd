class_name Movement
extends RefCounted


static func update(world: World) -> void:
	for id in world.sorted_ids():
		var u: Entity = world.entities[id]
		if u.kind != "unit":
			continue
		if not u.path.is_empty():
			var budget: int = Defs.UNITS[u.type]["speed"]
			while budget > 0 and not u.path.is_empty():
				var target := Fx.tile_center(u.path[0])
				var d := Fx.dist(u.pos, target)
				if d <= budget:
					u.pos = target
					budget -= d
					u.path.remove_at(0)
				else:
					u.pos = Fx.step_toward(u.pos, target, budget)
					budget = 0
			u.tile = Fx.to_tile(u.pos)
		if u.order == "move" and arrived(u):
			u.order = "idle"


## True when the unit has no path left to walk and none waiting to be computed.
static func arrived(u: Entity) -> bool:
	return u.path.is_empty() and not u.path_pending


## Queues a path request; the unit stands still until service_paths computes it.
static func plan_path(world: World, unit: Entity, goal: Vector2i) -> void:
	unit.path = []
	unit.path_goal = goal
	if not unit.path_pending:
		unit.path_pending = true
		world.path_queue.append(unit.id)


## Computes up to Defs.PATH_BUDGET queued paths (FIFO). Entries for removed units or
## units no longer pending are dropped without using budget.
static func service_paths(world: World) -> void:
	var done := 0
	var head := 0
	var q := world.path_queue
	while head < q.size() and done < Defs.PATH_BUDGET:
		var id: int = q[head]
		head += 1
		var u := world.get_entity(id)
		if u == null or not u.path_pending:
			continue
		u.path_pending = false
		u.path = Pathfinder.find_path(world.map, Fx.to_tile(u.pos), u.path_goal)
		done += 1
		if u.order == "gather":
			Gathering.path_ready(world, u)
		elif u.order == "build":
			Construction.path_ready(world, u)
	if head > 0:
		world.path_queue = q.slice(head)
