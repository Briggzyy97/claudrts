class_name MapGenerator
extends RefCounted

const WATER_BLOBS := 10
const RUIN_BLOBS := 18
const MAX_ATTEMPTS := 20
const CLEAR_RADIUS := 8
# [type, cluster size]
const CLUSTERS := [
	["food_crop", 4], ["food_crop", 4],
	["scrap_heap", 4], ["scrap_heap", 4],
	["fuel_well", 3], ["tech_cache", 2],
]
const EXTRA_NODES := 12
# Player-0-side enclave anchors (top-left of the 3x3 footprint): home, contested A, contested B.
const ENCLAVE_ANCHORS := [Vector2i(36, 26), Vector2i(38, 85), Vector2i(54, 69)]
const ENCLAVE_CLEAR_RADIUS := 5
const ENCLAVE_RESOURCE_GAP := 9000  # milli-tiles between an enclave centre and any resource
const NODE_TYPES := ["food_crop", "scrap_heap", "fuel_well", "tech_cache"]


static func generate(seed: int, size: int = 128) -> Dictionary:
	return _generate(seed, size, MAX_ATTEMPTS)


## `post_build` (tests only) may alter each attempt's map before the connectivity check.
static func _generate(seed: int, size: int, max_attempts: int, post_build: Callable = Callable()) -> Dictionary:
	var result: Dictionary = {}
	for attempt in maxi(max_attempts, 1):
		result = _build(seed + attempt, size)
		if post_build.is_valid():
			post_build.call(result.map)
		if starts_connected(result.map, result.starts[0], result.starts[1]) \
				and enclaves_reachable(result.map, result.starts[0], result.enclaves):
			return result
	_carve_corridor(result)
	return result


## Last resort when every attempt is disconnected: open a 3-wide L-shaped corridor from
## start 0 (along its row, then down start 1's column) plus its point mirror, and drop
## resource nodes on corridor tiles (mirror pairs go together) so they cannot block it.
static func _carve_corridor(result: Dictionary) -> void:
	var map: GameMap = result.map
	var size := map.size
	var a: Vector2i = result.starts[0]
	var b: Vector2i = result.starts[1]
	var carved: Dictionary = {}
	for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
		for w in range(-1, 2):
			carved[Vector2i(x, a.y + w)] = true
	for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
		for w in range(-1, 2):
			carved[Vector2i(b.x + w, y)] = true
	for t in carved.keys():
		carved[Vector2i(size - 1 - t.x, size - 1 - t.y)] = true
	for t in carved.keys():
		if map.in_bounds(t):
			map.set_terrain(t, GameMap.OPEN)
	var kept: Array = []
	for r in result.resources:
		if not carved.has(r.tile):
			kept.append(r)
	result.resources = kept


static func _build(seed: int, size: int) -> Dictionary:
	var rng := SimRng.new(seed)
	var map := GameMap.new(size)
	var half := size / 2
	var starts: Array[Vector2i] = [Vector2i(16, 16), Vector2i(size - 17, size - 17)]

	for i in WATER_BLOBS:
		_blob(map, rng, GameMap.WATER, half)
	for i in RUIN_BLOBS:
		_blob(map, rng, GameMap.RUIN, half)
	for y in half:
		for x in size:
			var t := Vector2i(x, y)
			if map.get_terrain(t) == GameMap.OPEN and rng.range_int(0, 9) == 0:
				map.set_terrain(t, GameMap.RUBBLE)

	# Clear the start area (player 0's; player 1's comes from the mirror).
	var s0 := starts[0]
	for dy in range(-CLEAR_RADIUS, CLEAR_RADIUS + 1):
		for dx in range(-CLEAR_RADIUS, CLEAR_RADIUS + 1):
			if dx * dx + dy * dy <= CLEAR_RADIUS * CLEAR_RADIUS:
				var t := s0 + Vector2i(dx, dy)
				if map.in_bounds(t) and t.y < half:
					map.set_terrain(t, GameMap.OPEN)

	# Enclave sites: anchors and their point mirrors; types shuffled (Fisher-Yates) with the map rng.
	var types: Array = Defs.ENCLAVE_TYPES.duplicate()
	for i in range(types.size() - 1, 0, -1):
		var j := rng.range_int(0, i)
		var tmp = types[i]
		types[i] = types[j]
		types[j] = tmp
	var enclaves: Array = []
	for k in ENCLAVE_ANCHORS.size():
		enclaves.append({"type": types[k], "tile": ENCLAVE_ANCHORS[k]})
	for k in ENCLAVE_ANCHORS.size():
		var a: Vector2i = ENCLAVE_ANCHORS[k]
		enclaves.append({"type": types[k], "tile": Vector2i(size - 3 - a.x, size - 3 - a.y)})
	var centres: Array[Vector2i] = []
	for e in enclaves:
		centres.append(Fx.tile_center(e.tile + Vector2i(1, 1)))

	var nodes: Array = _place_resources(map, rng, starts, half, centres)

	# Mirror terrain.
	for y in half:
		for x in size:
			map.set_terrain(Vector2i(size - 1 - x, size - 1 - y), map.get_terrain(Vector2i(x, y)))

	# Force every enclave site (footprint plus surroundings) open.
	for e in enclaves:
		var c: Vector2i = e.tile + Vector2i(1, 1)
		for dy in range(-ENCLAVE_CLEAR_RADIUS, ENCLAVE_CLEAR_RADIUS + 1):
			for dx in range(-ENCLAVE_CLEAR_RADIUS, ENCLAVE_CLEAR_RADIUS + 1):
				if dx * dx + dy * dy <= ENCLAVE_CLEAR_RADIUS * ENCLAVE_CLEAR_RADIUS and map.in_bounds(c + Vector2i(dx, dy)):
					map.set_terrain(c + Vector2i(dx, dy), GameMap.OPEN)

	var resources: Array = []
	for n in nodes:
		resources.append({"type": n.type, "tile": n.tile})
	for n in nodes:
		resources.append({"type": n.type, "tile": Vector2i(size - 1 - n.tile.x, size - 1 - n.tile.y)})

	return {"map": map, "starts": starts, "resources": resources, "enclaves": enclaves}


static func _blob(map: GameMap, rng: SimRng, kind: int, half: int) -> void:
	var cx := rng.range_int(0, map.size - 1)
	var cy := rng.range_int(0, half - 1)
	var r := rng.range_int(2, 5)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r:
				var t := Vector2i(cx + dx, cy + dy)
				if map.in_bounds(t) and t.y < half:
					map.set_terrain(t, kind)


# Player 0 resource nodes (all on OPEN tiles in y < half, >= 5 tiles from any start).
static func _place_resources(map: GameMap, rng: SimRng, starts: Array[Vector2i], half: int, centres: Array[Vector2i]) -> Array:
	var nodes: Array = []
	var used: Dictionary = {}
	var s0 := starts[0]
	for c in CLUSTERS:
		var anchor := Vector2i(-1, -1)
		for i in 500:
			var t := s0 + Vector2i(rng.range_int(-12, 12), rng.range_int(-12, 12))
			var d2 := (t - s0).length_squared()
			if d2 >= 36 and d2 <= 144 and _free(map, used, starts, half, centres, t):
				anchor = t
				break
		if anchor.x < 0:
			anchor = _scan(map, used, starts, half, centres, s0, 12, 36, 144)
		if anchor.x < 0:
			continue
		used[anchor] = true
		nodes.append({"type": c[0], "tile": anchor})
		var placed := 1
		for i in 100:
			if placed >= c[1]:
				break
			var t := anchor + Vector2i(rng.range_int(-2, 2), rng.range_int(-2, 2))
			if _free(map, used, starts, half, centres, t):
				used[t] = true
				nodes.append({"type": c[0], "tile": t})
				placed += 1
		while placed < c[1]:
			var t := _scan(map, used, starts, half, centres, anchor, 2, 0, 8)
			if t.x < 0:
				break
			used[t] = true
			nodes.append({"type": c[0], "tile": t})
			placed += 1
	for e in EXTRA_NODES:
		var type: String = NODE_TYPES[rng.range_int(0, NODE_TYPES.size() - 1)]
		var found := Vector2i(-1, -1)
		for i in 200:
			var t := Vector2i(rng.range_int(0, map.size - 1), rng.range_int(0, half - 1))
			if _free(map, used, starts, half, centres, t):
				found = t
				break
		if found.x < 0:
			found = _scan(map, used, starts, half, centres, Vector2i(map.size / 2, half / 2), map.size, 0, 1 << 30)
		if found.x >= 0:
			used[found] = true
			nodes.append({"type": type, "tile": found})
	return nodes


# Deterministic row-major fallback search around `center` (Chebyshev radius r, squared distance in [lo, hi]).
static func _scan(map: GameMap, used: Dictionary, starts: Array[Vector2i], half: int, centres: Array[Vector2i], center: Vector2i, r: int, lo: int, hi: int) -> Vector2i:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var d2 := dx * dx + dy * dy
			if d2 < lo or d2 > hi:
				continue
			var t := center + Vector2i(dx, dy)
			if _free(map, used, starts, half, centres, t):
				return t
	return Vector2i(-1, -1)


static func _free(map: GameMap, used: Dictionary, starts: Array[Vector2i], half: int, centres: Array[Vector2i], t: Vector2i) -> bool:
	if not map.in_bounds(t) or t.y >= half or used.has(t):
		return false
	if map.get_terrain(t) != GameMap.OPEN:
		return false
	for s in starts:
		if (t - s).length_squared() < 25:
			return false
	var tc := Fx.tile_center(t)
	for c in centres:
		if Fx.dist(tc, c) <= ENCLAVE_RESOURCE_GAP:
			return false
	return true


static func starts_connected(map: GameMap, a: Vector2i, b: Vector2i) -> bool:
	if not map.is_passable(a) or not map.is_passable(b):
		return false
	var visited := PackedByteArray()
	visited.resize(map.size * map.size)
	var queue: Array[Vector2i] = [a]
	visited[a.y * map.size + a.x] = 1
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		if cur == b:
			return true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = cur + d
			if map.is_passable(n) and visited[n.y * map.size + n.x] == 0:
				visited[n.y * map.size + n.x] = 1
				queue.append(n)
	return false


## True when some passable tile on every enclave's one-tile ring is reachable from `from`.
static func enclaves_reachable(map: GameMap, from: Vector2i, enclaves: Array) -> bool:
	if not map.is_passable(from):
		return false
	var visited := PackedByteArray()
	visited.resize(map.size * map.size)
	var queue: Array[Vector2i] = [from]
	visited[from.y * map.size + from.x] = 1
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = cur + d
			if map.is_passable(n) and visited[n.y * map.size + n.x] == 0:
				visited[n.y * map.size + n.x] = 1
				queue.append(n)
	for e in enclaves:
		var ok := false
		for y in range(e.tile.y - 1, e.tile.y + 4):
			for x in range(e.tile.x - 1, e.tile.x + 4):
				var t := Vector2i(x, y)
				if map.in_bounds(t) and map.is_passable(t) and visited[y * map.size + x] == 1:
					ok = true
		if not ok:
			return false
	return true
