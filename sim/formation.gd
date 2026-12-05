class_name Formation
extends RefCounted
## Group move goals: distinct passable tiles around a goal.

const _DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]


## BFS outward from nearest_passable(goal) over passable tiles of its region (neighbour
## order N, E, S, W); returns the first `n` tiles (fewer if the region is smaller).
static func spread(map: GameMap, goal: Vector2i, n: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if n <= 0 or not map.in_bounds(goal):
		return out
	var start := Pathfinder.nearest_passable(map, goal)
	var region := map.region_of(start)
	if region < 0:
		return out
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size() and out.size() < n:
		var cur := queue[head]
		head += 1
		out.append(cur)
		for d in _DIRS:
			var nb := cur + d
			if not seen.has(nb) and map.region_of(nb) == region:
				seen[nb] = true
				queue.append(nb)
	return out
