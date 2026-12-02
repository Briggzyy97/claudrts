class_name SelectionController
extends Control
## Full-screen input layer: click / box select own units, right-click orders.

const DRAG_THRESHOLD := 5.0

var game: Node3D  # view/game.gd root
var selected: Array = []

var _dragging := false
var _drag_start := Vector2.ZERO
var _drag_end := Vector2.ZERO


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(_delta: float) -> void:
	# Drop units that died or vanished.
	var alive: Array = []
	for id in selected:
		if game.world.get_entity(id) != null:
			alive.append(id)
	if alive.size() != selected.size():
		_set_selection(alive)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_dragging = true
					_drag_start = mb.position
					_drag_end = mb.position
				elif _dragging:
					_dragging = false
					_drag_end = mb.position
					_finish_select(mb.shift_pressed)
					queue_redraw()
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_right_click(mb.position)
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					game.camera.zoom(-1.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					game.camera.zoom(1.0)
	elif event is InputEventMouseMotion and _dragging:
		_drag_end = (event as InputEventMouseMotion).position
		queue_redraw()


func _draw() -> void:
	if _dragging and _drag_start.distance_to(_drag_end) >= DRAG_THRESHOLD:
		var r := Rect2(_drag_start, _drag_end - _drag_start).abs()
		draw_rect(r, Color(0.4, 1.0, 0.5, 0.15), true)
		draw_rect(r, Color(0.4, 1.0, 0.5, 0.9), false, 1.5)


## Screen point -> ground point in tiles (float), or null if the ray misses y = 0.
func ground_at(screen: Vector2) -> Variant:
	var cam: Camera3D = game.camera
	var origin := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	return Plane(Vector3.UP, 0.0).intersects_ray(origin, dir)


func _finish_select(additive: bool) -> void:
	var world: World = game.world
	var player: int = game.local_player
	var ids: Array = []
	if _drag_start.distance_to(_drag_end) >= DRAG_THRESHOLD:
		var rect := Rect2(_drag_start, _drag_end - _drag_start).abs()
		var cam: Camera3D = game.camera
		ids = OrderLogic.units_in_rect(world, player, rect, func(p: Vector3) -> Vector2: return cam.unproject_position(p))
	else:
		var g: Variant = ground_at(_drag_end)
		if g != null:
			var id := OrderLogic.entity_at(world, Vector2(g.x, g.z))
			var e: Entity = world.get_entity(id) if id >= 0 else null
			if e != null and e.kind == "unit" and e.owner == player:
				ids = [id]
	if additive:
		var merged := selected.duplicate()
		for id in ids:
			if not merged.has(id):
				merged.append(id)
		merged.sort()
		_set_selection(merged)
	else:
		_set_selection(ids)


func _right_click(screen: Vector2) -> void:
	if selected.is_empty():
		return
	var g: Variant = ground_at(screen)
	if g == null:
		return
	var world: World = game.world
	var max_t := world.map.size - 1
	var tile := Vector2i(clampi(int(floor(g.x)), 0, max_t), clampi(int(floor(g.z)), 0, max_t))
	var clicked := OrderLogic.entity_at(world, Vector2(g.x, g.z))
	var cmd := OrderLogic.order_for_right_click(world, game.local_player, selected, clicked, tile)
	if not cmd.is_empty():
		game.driver.queue(cmd)


func _set_selection(ids: Array) -> void:
	selected = ids
	game.entity_view.set_selected(selected)
