class_name Movement
extends RefCounted


static func update(world: World) -> void:
	for id in world.sorted_ids():
		var u: Entity = world.entities[id]
		if u.kind != "unit":
			continue
		if not world.map.is_passable(Fx.to_tile(u.pos)):
			_nudge_out(world, u)
		if not u.path.is_empty():
			var budget: int = Stats.unit(world, u.owner, u.type, "speed", 1)
			while budget > 0 and not u.path.is_empty():
				if not _can_enter(world.map, Fx.to_tile(u.pos), u.path[0]):
					# A building appeared on the route after it was planned: never step
					# into it; ask for a fresh path to the same goal.
					plan_path(world, u, u.path_goal)
					break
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
			u.amove_goal = Vector2i(-1, -1)


## Whether a unit standing on `from` may walk to the adjacent waypoint `to`: `to` passable
## and, for a diagonal step, no corner cutting (same rule as the pathfinder).
static func _can_enter(map: GameMap, from: Vector2i, to: Vector2i) -> bool:
	if not map.is_passable(to):
		return false
	if from.x != to.x and from.y != to.y:
		return map.is_passable(Vector2i(to.x, from.y)) and map.is_passable(Vector2i(from.x, to.y))
	return true


## The unit stands on a tile that became impassable (a building was placed on it): move it to
## the centre of the nearest passable tile and, if it was walking, re-plan to its goal.
static func _nudge_out(world: World, u: Entity) -> void:
	var t := Pathfinder.nearest_passable(world.map, Fx.to_tile(u.pos))
	if not world.map.is_passable(t):
		return
	u.pos = Fx.tile_center(t)
	u.tile = t
	if not u.path.is_empty():
		plan_path(world, u, u.path_goal)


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


## Like plan_path, but the unit keeps walking its current path while the request waits in
## the queue; service_paths replaces the path once the new one is computed.
static func replan_path(world: World, unit: Entity, goal: Vector2i) -> void:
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
