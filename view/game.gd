extends Node3D
## Root of game.tscn: owns the World (via SimDriver) and the view nodes.

var driver: SimDriver
var local_player := 0
var world: World

@onready var map_view: MapView = $MapView
@onready var entity_view: EntityView = $EntityView
@onready var camera: RtsCamera = $RtsCamera


func _ready() -> void:
	var seed := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed = int(arg.substr("--seed=".length()))
	world = MatchSetup.create(seed)
	driver = SimDriver.new(world)
	map_view.build(world.map)
	camera.map_size = float(world.map.size)
	var hub := _find_hub(local_player)
	if hub != null:
		camera.look_at_ground(EntityView.to_world(Vector2(hub.pos)))
	entity_view.sync(world, driver.alpha())


func _process(delta: float) -> void:
	driver.advance(delta)
	entity_view.sync(world, driver.alpha())


func _find_hub(player: int) -> Entity:
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "building" and e.type == "hub" and e.owner == player:
			return e
	return null
