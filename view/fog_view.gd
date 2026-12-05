class_name FogView
extends Node
## Uploads the local player's fog grid as the global shader texture `fog_texture`
## (R8, one texel per tile, linear-filtered by the shaders for soft edges) and the
## map size as `fog_map_size`. Re-uploads only when World.vis_version changes.

const LIT_SHADER := preload("res://shaders/fogged_lit.gdshader")
const SCAFFOLD_SHADER := preload("res://shaders/fogged_scaffold.gdshader")
const REVEAL_SHADER := preload("res://shaders/fogged_reveal.gdshader")

var world: World
var player := 0
var texture: ImageTexture

var _image: Image
var _bytes := PackedByteArray()
var _version := -1


## Fogged lit material (see shaders/fogged_lit.gdshaderinc for the parameters).
## `reveal`: construction reveal variant; set the per-instance `reveal_height`
## with GeometryInstance3D.set_instance_shader_parameter.
static func lit_material(params: Dictionary, scaffold: bool = false, reveal: bool = false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = REVEAL_SHADER if reveal else (SCAFFOLD_SHADER if scaffold else LIT_SHADER)
	for k in params:
		mat.set_shader_parameter(k, params[k])
	return mat


func build(p_world: World, p_player: int) -> void:
	world = p_world
	player = p_player
	var n := world.map.size
	_version = -1
	ViewRules.fog_bytes(world, player, _bytes)
	_image = Image.create_from_data(n, n, false, Image.FORMAT_R8, _bytes)
	texture = ImageTexture.create_from_image(_image)
	_version = world.vis_version
	RenderingServer.global_shader_parameter_set("fog_texture", texture)
	RenderingServer.global_shader_parameter_set("fog_map_size", float(n))
	_apply_haze()


func sync() -> void:
	if world == null or world.vis_version == _version:
		return
	_version = world.vis_version
	ViewRules.fog_bytes(world, player, _bytes)
	var n := world.map.size
	_image.set_data(n, n, false, Image.FORMAT_R8, _bytes)
	texture.update(_image)


## Mirrors the active Environment's depth fog into the haze globals (the fogged
## shaders override FOG so they can dim the haze in unexplored areas).
func _apply_haze() -> void:
	var color := Color(0, 0, 0, 1)
	var density := 0.0
	var vp := get_viewport() if is_inside_tree() else null
	var env: Environment = null
	if vp != null and vp.find_world_3d() != null:
		env = vp.find_world_3d().environment
	if env != null and env.fog_enabled:
		color = env.fog_light_color * env.fog_light_energy
		density = env.fog_density
	RenderingServer.global_shader_parameter_set("fog_haze_color", color)
	RenderingServer.global_shader_parameter_set("fog_haze_density", density)
