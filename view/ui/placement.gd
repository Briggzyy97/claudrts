class_name Placement
extends Node3D
## Building placement mode: a translucent footprint ghost that follows the
## cursor tile, green when placeable and affordable, red otherwise.

const GOOD := Color(0.35, 1.0, 0.45)
const BAD := Color(1.0, 0.3, 0.25)

var type := ""  # "" = inactive
var top_left := Vector2i.ZERO
var valid := false

var _box: MeshInstance3D
var _base: MeshInstance3D
var _box_mat: StandardMaterial3D
var _base_mat: StandardMaterial3D


## Footprint top-left for a cursor tile, so the cursor sits at (or near) the centre.
static func top_left_for(cursor: Vector2i, size: int) -> Vector2i:
	var h := (size - 1) / 2
	return cursor - Vector2i(h, h)


static func is_valid(world: World, player: int, building: String, tl: Vector2i) -> bool:
	var def := Defs.building_def(building)
	if def.is_empty():
		return false
	return world.can_place(player, building, tl) and Economy.can_afford(world, player, def["cost"])


func _ready() -> void:
	_box_mat = _material(0.28)
	_base_mat = _material(0.55)
	_box = MeshInstance3D.new()
	_box.mesh = BoxMesh.new()
	_box.material_override = _box_mat
	_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_box)
	_base = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	_base.mesh = plane
	_base.material_override = _base_mat
	_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_base)
	visible = false


func _material(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = false
	m.albedo_color = Color(GOOD, alpha)
	return m


func active() -> bool:
	return type != ""


## Enters placement mode. The ghost stays hidden (and invalid) until the first update_at
## gives it a real cursor tile, so it never flashes at a stale spot or reports a stale
## validity from the previous placement.
func begin(building: String) -> void:
	type = building
	valid = false
	visible = false


func cancel() -> void:
	type = ""
	visible = false


## Moves the ghost to the cursor tile and re-evaluates validity.
func update_at(world: World, player: int, cursor: Vector2i) -> void:
	if not active():
		return
	var size: int = Defs.building_def(type)["size"]
	top_left = top_left_for(cursor, size)
	valid = is_valid(world, player, type, top_left)
	var c := GOOD if valid else BAD
	_box_mat.albedo_color = Color(c, 0.28)
	_base_mat.albedo_color = Color(c, 0.55)
	var h := 0.9 if size > 1 else 1.2
	var centre := Vector3(top_left.x + size * 0.5, 0.0, top_left.y + size * 0.5)
	(_box.mesh as BoxMesh).size = Vector3(size - 0.08, h, size - 0.08)
	_box.position = centre + Vector3(0.0, h * 0.5, 0.0)
	_base.scale = Vector3(size, 1.0, size)
	_base.position = centre + Vector3(0.0, 0.04, 0.0)
	visible = true
