extends SceneTree
## Renders scenes/game.tscn and saves the viewport as a PNG.
## Usage: godot --path . -s tools/screenshot.gd -- --out=<path.png> [--seed=N] [--demo-gather] [--demo-select]

const WAIT_FRAMES := 30

var _frames := 0
var _out := "user://screenshot.png"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr("--out=".length())
	var scene: PackedScene = load("res://scenes/game.tscn")
	var game := scene.instantiate()
	root.add_child(game)
	var cam := game.get_node_or_null("RtsCamera")
	if cam != null:
		cam.edge_pan_enabled = false  # the virtual mouse may sit on a screen edge


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < WAIT_FRAMES:
		return false
	DirAccess.make_dir_recursive_absolute(_out.get_base_dir())
	var img := root.get_texture().get_image()
	var err := img.save_png(_out)
	print("screenshot ", _out, " ", img.get_size(), " err=", err)
	quit(0 if err == OK else 1)
	return true
