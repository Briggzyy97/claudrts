class_name SpatialGrid
extends RefCounted

## Uniform bucket grid over units and buildings (resources excluded). Cell = 4 tiles.
const CELL := 4 * Fx.SCALE

var _cells: int = 0
var _buckets: Array = []
var _world: World = null


## Clears and re-inserts every unit and building by centre, in ascending id order.
func rebuild(world: World) -> void:
	_world = world
	_cells = ceili(float(world.map.size) / 4.0)
	_buckets = []
	_buckets.resize(_cells * _cells)
	for i in _buckets.size():
		_buckets[i] = []
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "resource":
			continue
		_buckets[_index(_cell_x(e.pos.x), _cell_x(e.pos.y))].append(id)


func _cell_x(v: int) -> int:
	return clampi(v / CELL, 0, _cells - 1)


func _index(cx: int, cy: int) -> int:
	return cy * _cells + cx


## Ascending ids of units/buildings whose centre is within radius_milli of center
## (buildings also match within radius + half their footprint).
func query(center: Vector2i, radius_milli: int) -> Array:
	var out: Array = []
	if _world == null:
		return out
	# widest building half-footprint is bounded by the largest footprint present (<= 3 tiles)
	var reach := radius_milli + 3 * Fx.SCALE / 2 + 1
	var x0 := _cell_x(center.x - reach)
	var x1 := _cell_x(center.x + reach)
	var y0 := _cell_x(center.y - reach)
	var y1 := _cell_x(center.y + reach)
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			for id in _buckets[_index(cx, cy)]:
				var e: Entity = _world.entities.get(id, null)
				if e == null:
					continue
				var r := radius_milli
				if e.kind == "building":
					r += e.footprint * Fx.SCALE / 2
				if Fx.dist(e.pos, center) <= r:
					out.append(id)
	out.sort()
	return out
