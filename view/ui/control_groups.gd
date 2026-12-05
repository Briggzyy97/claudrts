class_name ControlGroups
extends RefCounted
## Control groups 1..9: pure id storage (view code, no Node APIs).

var groups: Dictionary = {}  # n -> Array of ids


## Ctrl+N. An empty selection is ignored so a stray key press cannot wipe a group.
func assign(n: int, ids: Array) -> void:
	if ids.is_empty():
		return
	groups[n] = ids.duplicate()


## Shift+N: adds `ids` to group n. An empty or fully dead group simply takes `ids`.
## Otherwise only compatible selections merge — units with units, buildings with
## buildings of the same type — so recalling never yields a mixed selection;
## anything else is ignored.
func add(n: int, ids: Array, world: World) -> void:
	if ids.is_empty():
		return
	var cur := recall(n, world)
	if cur.is_empty():
		assign(n, ids)
		return
	var a := world.get_entity(cur[0])
	var b := world.get_entity(ids[0])
	if b == null or a.kind != b.kind or (a.kind == "building" and a.type != b.type):
		return
	for id in ids:
		if not cur.has(id):
			cur.append(id)
	cur.sort()
	groups[n] = cur


## Mean position (tiles, float) of the living entities in `ids`, or null if none.
static func centre(world: World, ids: Array) -> Variant:
	var sum := Vector2.ZERO
	var count := 0
	for id in ids:
		var e := world.get_entity(id)
		if e != null:
			sum += Vector2(e.pos.x, e.pos.y) / 1000.0
			count += 1
	return sum / count if count > 0 else null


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
