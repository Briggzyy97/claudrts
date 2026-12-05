class_name MatchSetup
extends RefCounted


const GUARD_TYPES := ["warden", "warden", "warden", "sentinel", "sentinel"]


static func create(seed: int) -> World:
	var gen := MapGenerator.generate(seed)
	var w := World.new(gen["map"], 2)
	var starts: Array = gen["starts"]
	for p in 2:
		var s: Vector2i = starts[p]
		w.spawn_building(p, "hub", s - Vector2i(1, 1))
		# Point-mirrored: player 0 spawns below its hub, player 1 above (toward the centre).
		var side := 1 if p == 0 else -1
		for i in 3:
			w.spawn_unit(p, "scavenger", s + side * Vector2i(-1 + i, 3))
	for r in gen["resources"]:
		w.spawn_resource(r["type"], r["tile"])
	var enclaves: Array = gen["enclaves"]
	var guard_tiles: Array = []
	var size := w.map.size
	for k in enclaves.size():
		var en: Dictionary = enclaves[k]
		var home := w.spawn_building(-1, en["type"], en["tile"])
		var tiles: Array[Vector2i] = []
		if k < enclaves.size() / 2:
			var ring := _ring_tiles(w.map, home.tile, home.footprint)
			# Spread around the ring (indices 0, 3, 6, 9, 12) rather than clumped on one side.
			for i in GUARD_TYPES.size():
				var idx := i * 3 if ring.size() > 12 else i * ring.size() / GUARD_TYPES.size()
				tiles.append(ring[idx])
		else:
			# Mirror enclaves get the point mirror of their partner's guard tiles.
			for t in guard_tiles[k - enclaves.size() / 2]:
				tiles.append(Vector2i(size - 1 - t.x, size - 1 - t.y))
		guard_tiles.append(tiles)
		for i in GUARD_TYPES.size():
			w.make_guard(w.spawn_unit(-1, GUARD_TYPES[i], tiles[i]), home)
	return w


## Passable ring tiles around a footprint in ascending (y, x) order.
static func _ring_tiles(map: GameMap, top_left: Vector2i, f: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(top_left.y - 1, top_left.y + f + 1):
		for x in range(top_left.x - 1, top_left.x + f + 1):
			if x != top_left.x - 1 and x != top_left.x + f and y != top_left.y - 1 and y != top_left.y + f:
				continue
			if map.is_passable(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out
