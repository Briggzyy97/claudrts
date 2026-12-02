extends Node3D
## Root of game.tscn: owns the World (via SimDriver) and the view nodes.

var driver: SimDriver
var local_player := 0
var world: World

@onready var map_view: MapView = $MapView
@onready var entity_view: EntityView = $EntityView
@onready var camera: RtsCamera = $RtsCamera
@onready var hud: Hud = $Ui/Hud
@onready var selection: SelectionController = $Ui/SelectionController


func _ready() -> void:
	var seed := 1
	var demo_gather := false
	var demo_select := false
	var screenshot_mode := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed = int(arg.substr("--seed=".length()))
		elif arg == "--demo-gather":
			demo_gather = true
		elif arg == "--demo-select":
			demo_select = true
		elif arg.begins_with("--out="):
			screenshot_mode = true
	world = MatchSetup.create(seed)
	driver = SimDriver.new(world)
	map_view.build(world.map)
	camera.map_size = float(world.map.size)
	var hub := _find_hub(local_player)
	if hub != null:
		camera.look_at_ground(EntityView.to_world(Vector2(hub.pos)))
	hud.world = world
	hud.player = local_player
	selection.game = self
	if demo_gather:
		_demo_gather(screenshot_mode)
	if demo_select:
		selection._set_selection(_own_scavengers())
	entity_view.sync(world, driver.alpha())
	if demo_select:
		entity_view.set_selected(selection.selected)


## Sends player 0's scavengers to the scrap heap nearest their hub. Under the
## screenshot tool, also fast-forwards ~40 s of sim by stepping the driver.
func _demo_gather(fast_forward: bool) -> void:
	var hub := _find_hub(local_player)
	var best: Entity = null
	var best_d := 0
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "resource" and e.type == "scrap_heap":
			var d := Fx.dist(e.pos, hub.pos)
			if best == null or d < best_d:
				best = e
				best_d = d
	var ids := _own_scavengers()
	if best == null or ids.is_empty():
		return
	driver.queue(Commands.gather(local_player, ids, best.id))
	camera.look_at_ground(EntityView.to_world((Vector2(hub.pos) + Vector2(best.pos)) * 0.5))
	if fast_forward:
		for i in 800:
			driver.advance(driver.tick_length())


func _own_scavengers() -> Array:
	var ids: Array = []
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "unit" and e.type == "scavenger" and e.owner == local_player:
			ids.append(id)
	return ids


func _process(delta: float) -> void:
	driver.advance(delta)
	entity_view.sync(world, driver.alpha())


func _find_hub(player: int) -> Entity:
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "building" and e.type == "hub" and e.owner == player:
			return e
	return null
