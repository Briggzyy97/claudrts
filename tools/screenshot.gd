extends SceneTree
## Renders scenes/game.tscn and saves the viewport as a PNG.
## Usage: godot --path . -s tools/screenshot.gd -- --out=<path.png> [--seed=N] [--demo-gather] [--demo-select]
##        [--demo-fog] [--demo-ui] [--demo-ui-hub] [--demo-end] [--demo-build] [--demo-battle] [--demo-research] [--demo-enclave] [--demo-minimap] [--demo-hud] [--cam-height=H] [--kill-units=N] [--focus=X,Y]

const WAIT_FRAMES := 30

var _frames := 0
var _out := "user://screenshot.png"
var _cam_height := -1.0
var _focus := Vector2(-1, -1)
var _kill := 0  # --kill-units=N: remove N visible units just before capture (shows corpses)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr("--out=".length())
		elif arg.begins_with("--focus="):
			var parts := arg.substr("--focus=".length()).split(",")
			if parts.size() == 2:
				_focus = Vector2(float(parts[0]), float(parts[1]))
		elif arg.begins_with("--kill-units="):
			_kill = int(arg.substr("--kill-units=".length()))
		elif arg.begins_with("--cam-height="):
			_cam_height = float(arg.substr("--cam-height=".length()))
	var scene: PackedScene = load("res://scenes/game.tscn")
	var game := scene.instantiate()
	root.add_child(game)
	var cam := game.get_node_or_null("RtsCamera")
	if cam != null:
		cam.edge_pan_enabled = false  # the virtual mouse may sit on a screen edge
		if _cam_height > 0.0:
			cam.height = clampf(_cam_height, RtsCamera.MIN_HEIGHT, RtsCamera.MAX_HEIGHT)
			cam.look_at_ground(cam.focus)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2 and _focus.x >= 0.0:
		# game.gd's _ready (which centres on the hub) runs after _initialize.
		var cam := root.get_node_or_null("Game/RtsCamera")
		if cam != null:
			cam.look_at_ground(Vector3(_focus.x + 0.5, 0.0, _focus.y + 0.5))
	if _kill > 0 and _frames == WAIT_FRAMES - 2:
		var game := root.get_node_or_null("Game")
		if game != null:
			var ev: EntityView = game.entity_view
			var ids: Array = []
			for id in game.world.entities:
				var e: Entity = game.world.entities[id]
				if e.kind == "unit" and ev.nodes.has(id) and ev.nodes[id].visible:
					ids.append(id)
			var rts_cam := game.get_node_or_null("RtsCamera")
			var f: Vector3 = rts_cam.focus if rts_cam != null else Vector3.ZERO  # nearest the view centre first
			ids.sort_custom(func(a, b): return _dist_to_centre(game.world, a, f) < _dist_to_centre(game.world, b, f))
			for id in ids.slice(0, _kill):
				game.world.remove_entity(id)
	if _frames < WAIT_FRAMES:
		return false
	print("draw calls: ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var img := root.get_texture().get_image()
	var err := img.save_png(_out)
	print("screenshot ", _out, " ", img.get_size(), " err=", err)
	quit(0 if err == OK else 1)
	return true


static func _dist_to_centre(w: World, id: int, f: Vector3) -> float:
	return Vector2(w.entities[id].pos).distance_to(Vector2(f.x, f.z) * 1000.0)
