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
	return _nearest(map, t, -2)


## Nearest tile to `t` by squared distance (ties: lower y, then lower x) that is passable
## and, unless region == -2, in connected region `region`. Returns `t` if none exists.
static func _nearest(map: GameMap, t: Vector2i, region: int) -> Vector2i:
	if _accepts(map, t, region):
		return t
	var best := Vector2i(-1, -1)
	var best_d := -1
	for r in range(1, map.size + 1):
		# Every tile on Chebyshev ring r is at squared distance >= r*r.
		if best_d >= 0 and r * r > best_d:
			break
		for y in range(maxi(t.y - r, 0), mini(t.y + r, map.size - 1) + 1):
			var on_edge_row := y == t.y - r or y == t.y + r
			var step := 1 if on_edge_row else 2 * r
			var x := t.x - r
			while x <= t.x + r:
				var c := Vector2i(x, y)
				if _accepts(map, c, region):
					var d := (x - t.x) * (x - t.x) + (y - t.y) * (y - t.y)
					if best_d < 0 or d < best_d or (d == best_d and (y < best.y or (y == best.y and x < best.x))):
						best_d = d
						best = c
				x += step
	if best_d >= 0:
		return best
	return t


static func _accepts(map: GameMap, c: Vector2i, region: int) -> bool:
	if region == -2:
		return map.is_passable(c)
	return map.region_of(c) == region


static func approach_tile(map: GameMap, target: Vector2i, from: Vector2i, footprint: int = 1) -> Vector2i:
	var best := ring_tile(map, target, from, footprint)
	if best.x >= 0:
		return best
	return nearest_passable(map, target)


## Best passable tile on the one-tile ring around the footprint at `target` (prefers tiles
## in `from`'s region, then the closest to `from`; ties lower y, then x). (-1, -1) if the
## ring has no passable tile.
static func ring_tile(map: GameMap, target: Vector2i, from: Vector2i, footprint: int = 1) -> Vector2i:
	var x0 := target.x - 1
	var y0 := target.y - 1
	var x1 := target.x + footprint
	var y1 := target.y + footprint
	# Prefer ring tiles reachable from `from` (its region), when `from` is passable.
	var region := map.region_of(from)
	var best := Vector2i(-1, -1)
	var best_d := -1
	var best_reach := false
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if x != x0 and x != x1 and y != y0 and y != y1:
				continue
			var c := Vector2i(x, y)
			if not map.is_passable(c):
				continue
			var reach := region >= 0 and map.region_of(c) == region
			var d := (x - from.x) * (x - from.x) + (y - from.y) * (y - from.y)
			if best_d < 0 or (reach and not best_reach) or (reach == best_reach and d < best_d):
				best_d = d
				best = c
				best_reach = reach
	return best


static func find_path(map: GameMap, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var r := search(map, from, to)
	var path: Array[Vector2i] = r["path"]
	return path


## find_path plus diagnostics: {"path": Array[Vector2i], "expansions": int}.
## The goal is `to` when it is reachable from `from`; otherwise the nearest tile to `to`
## (squared distance, ties lower y then x) in `from`'s connected region, so A* always
## succeeds without flooding. If `from` itself is impassable, the goal is the nearest
## passable tile and the search stays bounded by MAX_EXPANSIONS.
static func search(map: GameMap, from: Vector2i, to: Vector2i) -> Dictionary:
	var empty: Array[Vector2i] = []
	if not map.in_bounds(from) or not map.in_bounds(to):
		return {"path": empty, "expansions": 0}
	var goal: Vector2i
	var region := map.region_of(from)
	if region >= 0:
		goal = _nearest(map, to, region)
	else:
		goal = nearest_passable(map, to)
	if not map.is_passable(goal) or goal == from:
		return {"path": empty, "expansions": 0}
	return _astar(map, from, goal)


static func _astar(map: GameMap, from: Vector2i, goal: Vector2i) -> Dictionary:
	if map.path_scratch == null or map.path_scratch.size != map.size:
		map.path_scratch = Scratch.new(map.size)
	return map.path_scratch.run(map, from, goal)


## A* working memory reused across searches on one map (kept on the GameMap instance).
## Per-node data is valid only where its stamp equals the current generation, so a new
## search starts by bumping `gen` instead of re-filling the arrays.
class Scratch:
	extends RefCounted

	const _GEN_MAX := 2147483000

	var size: int
	var gen: int = 0
	var g := PackedInt32Array()  # valid where seen[i] == gen
	var parent := PackedInt32Array()
	var seen := PackedInt32Array()
	var closed := PackedInt32Array()  # closed where closed[i] == gen
	# Binary min-heap of packed keys (first heap_n entries live); node_of maps insertion
	# counter -> node index.
	var heap := PackedInt64Array()
	var heap_n := 0
	var node_of := PackedInt32Array()

	func _init(p_size: int) -> void:
		size = p_size
		var n := size * size
		g.resize(n)
		parent.resize(n)
		seen.resize(n)
		closed.resize(n)

	func run(map: GameMap, from: Vector2i, goal: Vector2i) -> Dictionary:
		var empty: Array[Vector2i] = []
		gen += 1
		if gen >= _GEN_MAX:
			seen.fill(0)
			closed.fill(0)
			gen = 1
		# Read-only locals (copy-on-write: no copy is made).
		var terr := map.terrain
		var blk := map.blocked
		var start_i := from.y * size + from.x
		var goal_i := goal.y * size + goal.x
		heap_n = 0
		var counter := 0

		g[start_i] = 0
		seen[start_i] = gen
		var h0 := Pathfinder._octile(goal.x - from.x, goal.y - from.y)
		_push((h0 << _F_SHIFT) | (h0 << _H_SHIFT) | counter, start_i, counter)
		counter += 1

		var expansions := 0
		while heap_n > 0:
			# pop min
			var top := heap[0]
			heap_n -= 1
			var last := heap[heap_n]
			var hs := heap_n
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
			if closed[cur] == gen:
				continue
			closed[cur] = gen
			if cur == goal_i:
				var path: Array[Vector2i] = []
				var k := cur
				while k != start_i:
					path.append(Vector2i(k % size, k / size))
					k = parent[k]
				path.reverse()
				return {"path": path, "expansions": expansions}
			expansions += 1
			if expansions > MAX_EXPANSIONS:
				return {"path": empty, "expansions": expansions}

			var cx := cur % size
			var cy := cur / size
			var cg := g[cur]
			for d in _DIRS:
				var nx := cx + d.x
				var ny := cy + d.y
				if nx < 0 or ny < 0 or nx >= size or ny >= size:
					continue
				var ni := ny * size + nx
				if not _pass(terr, blk, ni):
					continue
				if d.z == DIAG_COST:
					# no corner cutting: both orthogonal neighbours must be passable
					if not _pass(terr, blk, cy * size + nx) or not _pass(terr, blk, ny * size + cx):
						continue
				if closed[ni] == gen:
					continue
				var ng := cg + d.z
				if seen[ni] == gen and ng >= g[ni]:
					continue
				seen[ni] = gen
				g[ni] = ng
				parent[ni] = cur
				var nh := Pathfinder._octile(goal.x - nx, goal.y - ny)
				_push(((ng + nh) << _F_SHIFT) | (nh << _H_SHIFT) | counter, ni, counter)
				counter += 1
		return {"path": empty, "expansions": expansions}

	static func _pass(terr: PackedByteArray, blk: PackedByteArray, i: int) -> bool:
		var v := terr[i]
		return (v == GameMap.OPEN or v == GameMap.RUBBLE) and blk[i] == 0

	func _push(key: int, node: int, counter: int) -> void:
		if counter < node_of.size():
			node_of[counter] = node
		else:
			node_of.append(node)
		if heap_n == heap.size():
			heap.append(key)
		var j := heap_n
		heap_n += 1
		while j > 0:
			var p := (j - 1) >> 1
			if heap[p] > key:
				heap[j] = heap[p]
				j = p
			else:
				break
		heap[j] = key
