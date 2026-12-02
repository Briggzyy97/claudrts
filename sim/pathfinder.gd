class_name Pathfinder
extends RefCounted
## Deterministic 8-directional A* on a GameMap. Integer-only.
## Costs: 10 orthogonal, 14 diagonal; octile heuristic; no diagonal corner-cutting.
## Open-set order: lower f, then lower h, then lower insertion counter.

const ORTHO_COST := 10
const DIAG_COST := 14
const MAX_EXPANSIONS := 20000
# Heap key packing: f (20 bits) | h (20 bits) | counter (23 bits).
const _H_SHIFT := 23
const _F_SHIFT := 43
const _CNT_MASK := (1 << 23) - 1
# Neighbour order is fixed (part of determinism): dx, dy, cost.
const _DIRS: Array[Vector3i] = [
	Vector3i(0, -1, 10), Vector3i(1, 0, 10), Vector3i(0, 1, 10), Vector3i(-1, 0, 10),
	Vector3i(1, -1, 14), Vector3i(1, 1, 14), Vector3i(-1, 1, 14), Vector3i(-1, -1, 14),
]


static func _octile(dx: int, dy: int) -> int:
	dx = absi(dx)
	dy = absi(dy)
	return ORTHO_COST * maxi(dx, dy) + (DIAG_COST - ORTHO_COST) * mini(dx, dy)


static func nearest_passable(map: GameMap, t: Vector2i) -> Vector2i:
	if map.is_passable(t):
		return t
	for r in range(1, map.size + 1):
		var best := Vector2i(-1, -1)
		var best_d := -1
		for y in range(t.y - r, t.y + r + 1):
			var on_edge_row := y == t.y - r or y == t.y + r
			var step := 1 if on_edge_row else 2 * r
			var x := t.x - r
			while x <= t.x + r:
				var c := Vector2i(x, y)
				if map.is_passable(c):
					var d := (x - t.x) * (x - t.x) + (y - t.y) * (y - t.y)
					if best_d < 0 or d < best_d:
						best_d = d
						best = c
				x += step
		if best_d >= 0:
			return best
	return t


static func approach_tile(map: GameMap, target: Vector2i, from: Vector2i, footprint: int = 1) -> Vector2i:
	var x0 := target.x - 1
	var y0 := target.y - 1
	var x1 := target.x + footprint
	var y1 := target.y + footprint
	var best := Vector2i(-1, -1)
	var best_d := -1
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if x != x0 and x != x1 and y != y0 and y != y1:
				continue
			var c := Vector2i(x, y)
			if not map.is_passable(c):
				continue
			var d := (x - from.x) * (x - from.x) + (y - from.y) * (y - from.y)
			if best_d < 0 or d < best_d:
				best_d = d
				best = c
	if best_d >= 0:
		return best
	return nearest_passable(map, target)


static func find_path(map: GameMap, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	if not map.in_bounds(from) or not map.in_bounds(to):
		return empty
	var goal := nearest_passable(map, to)
	if not map.is_passable(goal) or goal == from:
		return empty

	var size := map.size
	var n := size * size
	var start_i := from.y * size + from.x
	var goal_i := goal.y * size + goal.x

	var g := PackedInt32Array()
	g.resize(n)
	g.fill(-1)
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(-1)
	var closed := PackedByteArray()
	closed.resize(n)

	# Binary min-heap of packed keys; node_of maps insertion counter -> node index.
	var heap := PackedInt64Array()
	var node_of := PackedInt32Array()
	var counter := 0

	g[start_i] = 0
	var h0 := _octile(goal.x - from.x, goal.y - from.y)
	heap.append((h0 << _F_SHIFT) | (h0 << _H_SHIFT) | counter)
	node_of.append(start_i)
	counter += 1

	var expansions := 0
	while heap.size() > 0:
		# pop min
		var top := heap[0]
		var last := heap[heap.size() - 1]
		heap.resize(heap.size() - 1)
		var hs := heap.size()
		if hs > 0:
			var i := 0
			while true:
				var l := 2 * i + 1
				if l >= hs:
					break
				var r := l + 1
				var m := l
				if r < hs and heap[r] < heap[l]:
					m = r
				if heap[m] < last:
					heap[i] = heap[m]
					i = m
				else:
					break
			heap[i] = last

		var cur := node_of[top & _CNT_MASK]
		if closed[cur] == 1:
			continue
		closed[cur] = 1
		if cur == goal_i:
			var path: Array[Vector2i] = []
			var k := cur
			while k != start_i:
				path.append(Vector2i(k % size, k / size))
				k = parent[k]
			path.reverse()
			return path
		expansions += 1
		if expansions > MAX_EXPANSIONS:
			return empty

		var cx := cur % size
		var cy := cur / size
		var cg := g[cur]
		for d in _DIRS:
			var nx := cx + d.x
			var ny := cy + d.y
			if not map.is_passable(Vector2i(nx, ny)):
				continue
			if d.z == DIAG_COST:
				if not map.is_passable(Vector2i(nx, cy)) or not map.is_passable(Vector2i(cx, ny)):
					continue
			var ni := ny * size + nx
			if closed[ni] == 1:
				continue
			var ng := cg + d.z
			if g[ni] >= 0 and ng >= g[ni]:
				continue
			g[ni] = ng
			parent[ni] = cur
			var nh := _octile(goal.x - nx, goal.y - ny)
			var key := ((ng + nh) << _F_SHIFT) | (nh << _H_SHIFT) | counter
			node_of.append(ni)
			counter += 1
			# push + sift up
			heap.append(key)
			var j := heap.size() - 1
			while j > 0:
				var p := (j - 1) >> 1
				if heap[p] > key:
					heap[j] = heap[p]
					j = p
				else:
					break
			heap[j] = key
	return empty
