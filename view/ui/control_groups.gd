class_name ControlGroups
extends RefCounted
## Control groups 1..9: pure id storage (view code, no Node APIs).

var groups: Dictionary = {}  # n -> Array of ids


func assign(n: int, ids: Array) -> void:
	groups[n] = ids.duplicate()


## The group's ids that still exist in `world` (dead ids are dropped for good).
func recall(n: int, world: World) -> Array:
	var alive: Array = []
	for id in groups.get(n, []):
		if world.get_entity(id) != null:
			alive.append(id)
	groups[n] = alive
	return alive.duplicate()
