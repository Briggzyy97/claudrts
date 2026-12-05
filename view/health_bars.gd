class_name HealthBars
extends Node3D
## Billboarded health bars above entities (ViewRules.show_health_bar). One quad
## per bar; mesh and material are shared, ratio and colour are per-instance
## shader parameters, updated only when hp changes.

const SHADER := preload("res://shaders/health_bar.gdshader")
const COL_FULL := Color("#4cd964")
const COL_MID := Color("#ffd23f")
const COL_LOW := Color("#ff3b30")
const UNIT_WIDTH := 0.9
const BUILDING_WIDTH_PER_TILE := 0.75
const GAP := 0.35

var bars: Dictionary = {}  # entity id -> MeshInstance3D

var _ratios: Dictionary = {}  # entity id -> last uploaded ratio
var _mesh: QuadMesh
var _material: ShaderMaterial


static func bar_color(ratio: float) -> Color:
	if ratio > 0.5:
		return COL_MID.lerp(COL_FULL, (ratio - 0.5) * 2.0)
	return COL_LOW.lerp(COL_MID, maxf(ratio, 0.0) * 2.0)


func _ready() -> void:
	_mesh = QuadMesh.new()
	_mesh.size = Vector2(1.0, 1.0)
	_material = ShaderMaterial.new()
	_material.shader = SHADER


func sync(world: World, ev: EntityView) -> void:
	for id in ev.nodes:
		var node: MeshInstance3D = ev.nodes[id]
		var e: Entity = world.entities.get(id, null)
		var bar: MeshInstance3D = bars.get(id, null)
		if e == null or not node.visible or not ViewRules.show_health_bar(e, ev.is_selected(id)):
			if bar != null:
				bar.visible = false
			continue
		if bar == null:
			bar = _create(e)
			bars[id] = bar
			add_child(bar)
		bar.visible = true
		bar.position = node.position + Vector3(0.0, EntityView.top_height(e) + GAP, 0.0)
		var ratio := clampf(float(e.hp) / float(maxi(e.max_hp, 1)), 0.0, 1.0)
		if _ratios.get(id, -1.0) != ratio:
			_ratios[id] = ratio
			bar.set_instance_shader_parameter("ratio", ratio)
			bar.set_instance_shader_parameter("fill_color", bar_color(ratio))
	for id in bars.keys():
		if not ev.nodes.has(id):
			bars[id].queue_free()
			bars.erase(id)
			_ratios.erase(id)


func _create(e: Entity) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Bar_%d" % e.id
	mi.mesh = _mesh
	mi.material_override = _material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var w := UNIT_WIDTH
	if e.kind == "building":
		w = maxf(UNIT_WIDTH, BUILDING_WIDTH_PER_TILE * e.footprint)
	mi.scale = Vector3(w, 1.0, 1.0)
	# The billboard moves vertices in the shader; keep culling from dropping it.
	mi.extra_cull_margin = 2.0
	return mi
