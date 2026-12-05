class_name CorpseView
extends Node3D
## Toppling, sinking corpses of units that died in view. Children are MeshInstance3Ds.

const TOPPLE := 0.4
const SINK := 1.6
const MAX_CORPSES := 60
const SINK_DEPTH := 0.5

var _age: Dictionary = {}  # MeshInstance3D -> seconds
var _base: Dictionary = {}  # MeshInstance3D -> Transform3D


func spawn(mesh: Mesh, material: Material, xform: Transform3D) -> void:
	while get_child_count() >= MAX_CORPSES:
		var old := get_child(0)
		remove_child(old)
		_forget(old)
		old.queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	add_child(mi)
	mi.transform = xform
	_base[mi] = xform
	_age[mi] = 0.0


func _forget(n: Node) -> void:
	_age.erase(n)
	_base.erase(n)


func advance(delta: float) -> void:
	for mi in _age.keys():
		var a: float = _age[mi] + delta
		if a >= TOPPLE + SINK:
			remove_child(mi)
			_forget(mi)
			mi.queue_free()
			continue
		_age[mi] = a
		var base: Transform3D = _base[mi]
		var k := clampf(a / TOPPLE, 0.0, 1.0)
		var b := base.basis * Basis(Vector3.RIGHT, -k * PI * 0.5)
		var sink := clampf((a - TOPPLE) / SINK, 0.0, 1.0)
		mi.transform = Transform3D(b, base.origin + Vector3(0, -SINK_DEPTH * sink, 0))
