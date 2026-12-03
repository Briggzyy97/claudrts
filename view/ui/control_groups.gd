class_name ControlGroups
extends RefCounted
## Control groups 1..9: pure id storage (view code, no Node APIs).

var groups: Dictionary = {}  # n -> Array of ids


## Ctrl+N. An empty selection is ignored so a stray key press cannot wipe a group.
func assign(n: int, ids: Array) -> void:
	if ids.is_empty():
		return
	groups[n] = ids.duplicate()


## The group's ids that still exist in `world` (dead ids are dropped for good).
func recall(n: int, world: World) -> Array:
	var alive: Array = []
	for id in groups.get(n, []):
		if world.get_entity(id) != null:
			alive.append(id)
	groups[n] = alive
	return alive.duplicate()


## Selection after pressing N: the group's living ids, or `current` unchanged when the group
## is empty, never assigned, or entirely dead.
func selection_after_recall(n: int, world: World, current: Array) -> Array:
	var ids := recall(n, world)
	return current if ids.is_empty() else ids
