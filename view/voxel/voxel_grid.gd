class_name VoxelGrid
extends RefCounted
## Dense voxel grid. x right, y up, z index 0 is the FRONT (mesh -Z side).
## Cells hold a Color or null (empty).

var size: Vector3i
## Offset (metres, mesh space) applied when meshing. The default centres x/z on 0
## with the base at y 0, assuming VoxelMesher.VOXEL. z index 0 is the lowest z (-Z).
var origin: Vector3
var _cells: Array = []


func _init(sx: int, sy: int, sz: int) -> void:
	size = Vector3i(sx, sy, sz)
	_cells.resize(sx * sy * sz)
	origin = Vector3(-sx * 0.5, 0.0, -sz * 0.5) * VoxelMesher.VOXEL


func in_bounds(p: Vector3i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.z >= 0 and p.x < size.x and p.y < size.y and p.z < size.z


func _idx(p: Vector3i) -> int:
	return (p.z * size.y + p.y) * size.x + p.x


func set_v(p: Vector3i, c: Color) -> void:
	if in_bounds(p):
		_cells[_idx(p)] = c


## Colour at p, or null when empty / out of range.
func get_v(p: Vector3i) -> Variant:
	if not in_bounds(p):
		return null
	return _cells[_idx(p)]


func fill(from: Vector3i, to: Vector3i, c: Color) -> void:
	_box(from, to, c, true)


func clear(from: Vector3i, to: Vector3i) -> void:
	_box(from, to, Color.BLACK, false)


func _box(from: Vector3i, to: Vector3i, c: Color, solid: bool) -> void:
	var lo := Vector3i(mini(from.x, to.x), mini(from.y, to.y), mini(from.z, to.z)).max(Vector3i.ZERO)
	var hi := Vector3i(maxi(from.x, to.x), maxi(from.y, to.y), maxi(from.z, to.z)).min(size - Vector3i.ONE)
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				_cells[_idx(Vector3i(x, y, z))] = c if solid else null


## Integer 3D line (inclusive of both ends), dominant-axis stepping.
func line(a: Vector3i, b: Vector3i, c: Color) -> void:
	var d := b - a
	var n := maxi(absi(d.x), maxi(absi(d.y), absi(d.z)))
	if n == 0:
		set_v(a, c)
		return
	for i in n + 1:
		var t := float(i) / float(n)
		set_v(Vector3i(roundi(a.x + d.x * t), roundi(a.y + d.y * t), roundi(a.z + d.z * t)), c)


## Copies the x < sx/2 half onto the other half (x -> sx-1-x), overwriting it.
func mirror_x() -> void:
	for z in size.z:
		for y in size.y:
			for x in size.x / 2:
				_cells[_idx(Vector3i(size.x - 1 - x, y, z))] = _cells[_idx(Vector3i(x, y, z))]


func count() -> int:
	var n := 0
	for c in _cells:
		if c != null:
			n += 1
	return n
