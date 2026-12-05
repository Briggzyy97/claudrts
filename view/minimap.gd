class_name Minimap
extends Control
## Bottom-left minimap: terrain x fog texture, entity dots, the camera view outline and
## alert pings. Left-click / drag moves the camera (in T mode a left-click attack-moves);
## right-click gives the same order a world right-click on that ground point would.
## Rules live in MinimapLogic; this node only draws and forwards input.

const PX := 200
const REFRESH := 0.1  # seconds between redraws / texture checks (<= 10 Hz)
const PING_SECONDS := 2.0
const PING_COLOR := Color("#ff6b5a")
const VIEW_COLOR := Color(1.0, 1.0, 1.0, 0.9)

var world: World
var player := 0
var camera: RtsCamera
var selection: SelectionController

var _tex: ImageTexture
var _img: Image
var _bytes := PackedByteArray()
var _fog := PackedByteArray()
var _terrain := PackedByteArray()  # rgb per tile, built once per map
var _built_map: GameMap
var _built_version := -1
var _acc := REFRESH
var _dots: Array = []
var _pings: Array = []  # {tile: Vector2, age: float, dur: float}
var _dragging := false


func _init() -> void:
	custom_minimum_size = Vector2(PX, PX)
	size = Vector2(PX, PX)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


## Flashes a pulsing ring at `tile` (tiles, float) for `duration` seconds.
func ping(tile: Vector2, duration: float = PING_SECONDS) -> void:
	_pings.append({"tile": tile, "age": 0.0, "dur": duration})
	queue_redraw()


func _process(delta: float) -> void:
	if world == null:
		return
	for p in _pings:
		p.age += delta
	_pings = _pings.filter(func(p): return p.age < p.dur)
	_acc += delta
	if _acc < REFRESH:
		return
	_acc = 0.0
	_refresh_texture()
	_dots = MinimapLogic.dots(world, player)
	queue_redraw()


## Rebuilds the terrain x fog image only when the map or the fog changed.
func _refresh_texture() -> void:
	var n := world.map.size
	if _built_map != world.map:
		_built_map = world.map
		_built_version = -1
		_terrain.resize(n * n * 3)
		for y in n:
			for x in n:
				var c := MinimapLogic.terrain_color(world.map.get_terrain(Vector2i(x, y)))
				var i := (y * n + x) * 3
				_terrain[i] = c.r8
				_terrain[i + 1] = c.g8
				_terrain[i + 2] = c.b8
	if world.vis_version == _built_version and _tex != null:
		return
	_built_version = world.vis_version
	ViewRules.fog_bytes(world, player, _fog)
	_bytes.resize(n * n * 3)
	var dim := MinimapLogic.EXPLORED_BRIGHTNESS
	for i in n * n:
		var f := _fog[i]
		var k := i * 3
		if f == ViewRules.FOG_VISIBLE:
			_bytes[k] = _terrain[k]
			_bytes[k + 1] = _terrain[k + 1]
			_bytes[k + 2] = _terrain[k + 2]
		elif f == ViewRules.FOG_EXPLORED:
			_bytes[k] = int(_terrain[k] * dim)
			_bytes[k + 1] = int(_terrain[k + 1] * dim)
			_bytes[k + 2] = int(_terrain[k + 2] * dim)
		else:
			_bytes[k] = 0
			_bytes[k + 1] = 0
			_bytes[k + 2] = 0
	if _img == null or _img.get_width() != n:
		_img = Image.create_from_data(n, n, false, Image.FORMAT_RGB8, _bytes)
		_tex = ImageTexture.create_from_image(_img)
	else:
		_img.set_data(n, n, false, Image.FORMAT_RGB8, _bytes)
		_tex.update(_img)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0))
	if world == null:
		return
	var n := world.map.size
	if _tex != null:
		draw_texture_rect(_tex, Rect2(Vector2.ZERO, Vector2(PX, PX)), false)
	for d in _dots:
		var p := MinimapLogic.to_px(d.pos, n, PX)
		var s := float(d.size)
		var r := Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s))
		if d.size > MinimapLogic.UNIT_SIZE:
			draw_rect(r.grow(1.0), Color(0, 0, 0, 0.7))
		draw_rect(r, d.color)
	_draw_view(n)
	for pg in _pings:
		_draw_ping(MinimapLogic.to_px(pg.tile, n, PX), pg.age, pg.dur)


## Outline of what the camera sees: the four screen corners hit on the ground.
func _draw_view(n: int) -> void:
	if selection == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var corners: Array = []
	for c in [Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]:
		corners.append(selection.ground_at(c))
	var quad := MinimapLogic.camera_quad(corners)
	if quad.is_empty():
		return
	var pts := PackedVector2Array()
	for q in quad:
		pts.append(MinimapLogic.to_px(q, n, PX))
	draw_polyline(pts, Color(0, 0, 0, 0.45), 3.0, true)
	draw_polyline(pts, VIEW_COLOR, 1.5, true)


## Two expanding, fading rings per second plus a solid centre.
func _draw_ping(c: Vector2, age: float, dur: float) -> void:
	var fade := clampf((dur - age) / 0.4, 0.0, 1.0)  # fades out over the last 0.4 s
	for k in 2:
		var ph := fmod(age * 1.25 + k * 0.5, 1.0)
		var col := PING_COLOR
		col.a = (1.0 - ph) * fade
		draw_arc(c, 4.0 + ph * 16.0, 0.0, TAU, 32, col, 2.0, true)
	var dot := PING_COLOR
	dot.a = fade
	draw_circle(c, 3.0, dot)


func _ground(local: Vector2) -> Vector2:
	return MinimapLogic.to_tile(local, world.map.size, PX)


func _gui_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed and selection != null and selection.attack_move_mode:
					selection.attack_move_at(selection.tile_of(_ground(mb.position)), mb.shift_pressed)
				elif mb.pressed:
					_dragging = true
					_look(mb.position)
				else:
					_dragging = false
			MOUSE_BUTTON_RIGHT:
				if mb.pressed and selection != null:
					selection.right_click_ground(_ground(mb.position))
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed and camera != null:
					camera.zoom(-1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed and camera != null:
					camera.zoom(1.0)
		accept_event()
	elif event is InputEventMouseMotion:
		if _dragging:
			_look((event as InputEventMouseMotion).position)
		accept_event()


func _look(local: Vector2) -> void:
	if camera == null:
		return
	var g := _ground(local)
	camera.look_at_ground(Vector3(g.x, 0.0, g.y))
	queue_redraw()  # keep the view outline under the cursor while dragging
