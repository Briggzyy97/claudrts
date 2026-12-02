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
		if u.order == "move" and u.path.is_empty():
			u.order = "idle"


static func plan_path(world: World, unit: Entity, goal: Vector2i) -> void:
	unit.path = Pathfinder.find_path(world.map, Fx.to_tile(unit.pos), goal)
