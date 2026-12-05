class_name CaptureBars
extends Node3D
## World-space capture-progress bars over enclaves (ViewRules.show_capture_bar):
## filled to capture_progress / CAPTURE_TICKS in the capturing player's colour.
## Same billboard shader as HealthBars; one shared quad mesh and one shared material
## (a little taller than health bars), ratio and colour as per-instance parameters.

const SHADER := preload("res://shaders/health_bar.gdshader")
const WIDTH_PER_TILE := 0.85
const GAP := 0.75  # above the enclave top, clear of a selected entity's health bar
const NEUTRAL_FILL := Color("#e8c25a")

var bars: Dictionary = {}  # enclave id -> MeshInstance3D

var _state: Dictionary = {}  # enclave id -> [ratio, capture_player] last uploaded
var _mesh: QuadMesh
var _material: ShaderMaterial


static func fill_color(capture_player: int) -> Color:
	if capture_player >= 0 and capture_player < EntityView.TEAM_COLORS.size():
		return EntityView.TEAM_COLORS[capture_player].lightened(0.15)
	return NEUTRAL_FILL


func _ready() -> void:
	_mesh = QuadMesh.new()
	_mesh.size = Vector2(1.0, 1.0)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("bar_height", 0.24)
	_material.set_shader_parameter("back_color", Color(0.12, 0.1, 0.06, 0.9))


func sync(world: World, ev: EntityView, player: int) -> void:
	for id in ev.nodes:
		var e: Entity = world.entities.get(id, null)
		var bar: MeshInstance3D = bars.get(id, null)
		if e == null or not ev.nodes[id].visible or not ViewRules.show_capture_bar(world, player, e):
			if bar != null:
				bar.visible = false
			continue
		if bar == null:
			bar = _create(e)
			bars[id] = bar
			add_child(bar)
		bar.visible = true
		bar.position = ev.nodes[id].position + Vector3(0.0, EntityView.top_height(e) + GAP, 0.0)
		var st := [ViewRules.capture_ratio(e), e.capture_player]
		if _state.get(id, []) != st:
			_state[id] = st
			bar.set_instance_shader_parameter("ratio", st[0])
			bar.set_instance_shader_parameter("fill_color", fill_color(e.capture_player))
	for id in bars.keys():
		if not ev.nodes.has(id):
			bars[id].queue_free()
			bars.erase(id)
			_state.erase(id)


func _create(e: Entity) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Capture_%d" % e.id
	mi.mesh = _mesh
	mi.material_override = _material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(WIDTH_PER_TILE * maxi(e.footprint, 1), 1.0, 1.0)
	mi.extra_cull_margin = 2.0
	return mi
