class_name SpatialGrid
extends RefCounted

## Uniform bucket grid over units and buildings (resources excluded). Cell = 4 tiles.
const CELL := 4 * Fx.SCALE

var _cells: int = 0
var _buckets: Array = []
var _max_half: int = 0


## Clears and re-inserts every unit and building by centre, in ascending id order.
func rebuild(world: World) -> void:
	var cells := ceili(float(world.map.size) / 4.0)
	if cells != _cells:
		_cells = cells
		_buckets = []
		_buckets.resize(_cells * _cells)
		for i in _buckets.size():
			_buckets[i] = []
	else:
		for b in _buckets:
			b.clear()
	_max_half = 0
	for def in Defs.BUILDINGS.values():
		_max_half = maxi(_max_half, int(def["size"]) * Fx.SCALE / 2)
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "resource":
			continue
		var half := e.footprint * Fx.SCALE / 2 if e.kind == "building" else 0
		# entry: (id, centre x, centre y, half footprint); no reference back to the world
		_buckets[_index(_cell_x(e.pos.x), _cell_x(e.pos.y))].append(Vector4i(id, e.pos.x, e.pos.y, half))


func _cell_x(v: int) -> int:
	return clampi(v / CELL, 0, _cells - 1)


func _index(cx: int, cy: int) -> int:
	return cy * _cells + cx


## Ascending ids of units/buildings whose centre is within radius_milli of center
## (buildings also match within radius + half their footprint).
func query(center: Vector2i, radius_milli: int) -> Array:
	var out: Array = []
	if _cells == 0:
		return out
	var reach := radius_milli + _max_half + 1
	var x0 := _cell_x(center.x - reach)
	var x1 := _cell_x(center.x + reach)
	var y0 := _cell_x(center.y - reach)
	var y1 := _cell_x(center.y + reach)
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			for en: Vector4i in _buckets[_index(cx, cy)]:
				if Fx.dist(Vector2i(en.y, en.z), center) <= radius_milli + en.w:
					out.append(en.x)
	out.sort()
	return out
