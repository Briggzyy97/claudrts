class_name GameMap
extends RefCounted

const OPEN := 0
const RUBBLE := 1
const WATER := 2
const RUIN := 3

var size: int
var terrain: PackedByteArray
var blocked: PackedByteArray  # 1 = occupied by building/resource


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


func set_blocked(t: Vector2i, b: bool) -> void:
	blocked[t.y * size + t.x] = 1 if b else 0


func is_passable(t: Vector2i) -> bool:
	if not in_bounds(t):
		return false
	var v := terrain[t.y * size + t.x]
	return (v == OPEN or v == RUBBLE) and blocked[t.y * size + t.x] == 0
