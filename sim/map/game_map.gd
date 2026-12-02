class_name GameMap
extends RefCounted

const OPEN := 0
const RUBBLE := 1
const WATER := 2
const RUIN := 3

var size: int
var terrain: PackedByteArray
var blocked: PackedByteArray  # 1 = occupied by building/resource
# Connected-region label per tile (-1 = impassable); 4-connectivity, which equals the
# pathfinder's 8-connectivity without corner cutting. Rebuilt lazily after any change.
var _regions := PackedInt32Array()
var _regions_dirty := true
# Pathfinder.Scratch: A* buffers reused across searches on this map (untyped to avoid a
# class cycle; created lazily by Pathfinder).
var path_scratch = null


func _init(p_size: int) -> void:
	size = p_size
	terrain = PackedByteArray()
	terrain.resize(size * size)
	blocked = PackedByteArray()
	blocked.resize(size * size)


func in_bounds(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < size and t.y < size


func get_terrain(t: Vector2i) -> int:
	return terrain[t.y * size + t.x]


func set_terrain(t: Vector2i, v: int) -> void:
	terrain[t.y * size + t.x] = v
	_regions_dirty = true


func set_blocked(t: Vector2i, b: bool) -> void:
	var v := 1 if b else 0
	if blocked[t.y * size + t.x] != v:
		blocked[t.y * size + t.x] = v
		_regions_dirty = true


func is_passable(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var v := terrain[t.y * size + t.x]
	return (v == OPEN or v == RUBBLE) and blocked[t.y * size + t.x] == 0


## Connected-region id of a passable tile, -1 if impassable or out of bounds.
## Ids are assigned in row-major order of each region's first tile (deterministic).
func region_of(t: Vector2i) -> int:
	if not is_passable(t):
		return -1
	if _regions_dirty:
		_label_regions()
	return _regions[t.y * size + t.x]


func _label_regions() -> void:
	var n := size * size
	_regions.resize(n)
	_regions.fill(-1)
	var queue := PackedInt32Array()
	queue.resize(n)
	var next_label := 0
	for start in n:
		if _regions[start] != -1 or not _passable_i(start):
			continue
		_regions[start] = next_label
		queue[0] = start
		var head := 0
		var tail := 1
		while head < tail:
			var cur := queue[head]
			head += 1
			var cx := cur % size
			if cx > 0 and _regions[cur - 1] == -1 and _passable_i(cur - 1):
				_regions[cur - 1] = next_label
				queue[tail] = cur - 1
				tail += 1
			if cx < size - 1 and _regions[cur + 1] == -1 and _passable_i(cur + 1):
				_regions[cur + 1] = next_label
				queue[tail] = cur + 1
				tail += 1
			if cur >= size and _regions[cur - size] == -1 and _passable_i(cur - size):
				_regions[cur - size] = next_label
				queue[tail] = cur - size
				tail += 1
			if cur + size < n and _regions[cur + size] == -1 and _passable_i(cur + size):
				_regions[cur + size] = next_label
				queue[tail] = cur + size
				tail += 1
		next_label += 1
	_regions_dirty = false


func _passable_i(i: int) -> bool:
	var v := terrain[i]
	return (v == OPEN or v == RUBBLE) and blocked[i] == 0
