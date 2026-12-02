class_name RtsCamera
extends Camera3D
## Top-down RTS camera: fixed 55° pitch looking north (-Z), pans over a focus
## point on the ground, zooms by changing height. Clamped to the map.

const PITCH_DEG := 55.0
const MIN_HEIGHT := 12.0
const MAX_HEIGHT := 60.0
const EDGE_MARGIN := 20.0
const ZOOM_STEP := 3.0
const PAN_SPEED := 1.1  # world units per second per metre of height

var map_size := 128.0
var focus := Vector3(64.0, 0.0, 64.0)
var height := 26.0
var edge_pan_enabled := true


func _ready() -> void:
	rotation_degrees = Vector3(-PITCH_DEG, 0.0, 0.0)
	_apply()


func look_at_ground(p: Vector3) -> void:
	focus = Vector3(p.x, 0.0, p.z)
	_apply()


func zoom(steps: float) -> void:
	height = clampf(height + steps * ZOOM_STEP, MIN_HEIGHT, MAX_HEIGHT)
	_apply()


func pan(dir: Vector2, delta: float) -> void:
	if dir == Vector2.ZERO:
		return
	var v := dir.normalized() * PAN_SPEED * height * delta
	focus += Vector3(v.x, 0.0, v.y)
	_apply()


func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1.0
	if edge_pan_enabled and DisplayServer.window_is_focused():
		var vp := get_viewport()
		var size := vp.get_visible_rect().size
		var m := vp.get_mouse_position()
		if Rect2(Vector2.ZERO, size).has_point(m):
			if m.x < EDGE_MARGIN:
				dir.x -= 1.0
			elif m.x > size.x - EDGE_MARGIN:
				dir.x += 1.0
			if m.y < EDGE_MARGIN:
				dir.y -= 1.0
			elif m.y > size.y - EDGE_MARGIN:
				dir.y += 1.0
	pan(dir, delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(-1.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0)


func _apply() -> void:
	focus.x = clampf(focus.x, 0.0, map_size)
	focus.z = clampf(focus.z, 0.0, map_size)
	var back := height / tan(deg_to_rad(PITCH_DEG))
	position = focus + Vector3(0.0, height, back)
