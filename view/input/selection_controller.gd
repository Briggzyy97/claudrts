class_name SelectionController
extends Control
## Full-screen world input layer (UI panels sit above it and stop their clicks):
## click / box select, right-click orders, building placement, command-card
## hotkeys, control groups.

const DRAG_THRESHOLD := 5.0

var game: Node3D  # view/game.gd root
var selected: Array = []  # own units, or exactly one own building
var groups := ControlGroups.new()
var placement: Placement  # set by game.gd

var _dragging := false
var _drag_start := Vector2.ZERO
var _drag_end := Vector2.ZERO
var _cursor_pinned := false  # screenshot demo: ghost stays where it was put


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(_delta: float) -> void:
	# Drop entities that died or vanished.
	var alive: Array = []
	for id in selected:
		if game.world.get_entity(id) != null:
			alive.append(id)
	if alive.size() != selected.size():
		_set_selection(alive)
	if placement != null and placement.active():
		if _builders().is_empty():
			placement.cancel()
		elif not _cursor_pinned and get_viewport().gui_get_hovered_control() == self:
			var t: Variant = _tile_at(get_viewport().get_mouse_position())
			if t != null:
				placement.update_at(game.world, game.local_player, t)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed and placement != null and placement.active():
					_place(mb.position, mb.shift_pressed)
				elif mb.pressed:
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
					if placement != null and placement.active():
						placement.cancel()
					else:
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


## Keyboard: command-card hotkeys, Esc, control groups. Ignored while a text field
## has focus.
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var k := event as InputEventKey
	var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
	if code == KEY_ESCAPE:
		if placement != null and placement.active():
			placement.cancel()
		else:
			_set_selection([])
		get_viewport().set_input_as_handled()
		return
	if code >= KEY_1 and code <= KEY_9:
		var n := int(code - KEY_0)
		if k.ctrl_pressed or k.meta_pressed:
			groups.assign(n, selected)
		else:
			var ids := groups.selection_after_recall(n, game.world, selected)
			if ids != selected:
				_set_selection(ids)
		get_viewport().set_input_as_handled()
		return
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed:
		return
	var key := OS.get_keycode_string(code)
	var b := CommandCard.button_for_key(current_buttons(), key)
	if not b.is_empty():
		activate(b)
		get_viewport().set_input_as_handled()


func current_buttons() -> Array:
	return CommandCard.buttons_for(game.world, game.local_player, selected)


## Runs a command-card button (from a click or its hotkey). Disabled -> no-op.
func activate(b: Dictionary) -> void:
	if not b.get("enabled", false):
		return
	var p: int = game.local_player
	match b.action:
		"build":
			if placement != null:
				_cursor_pinned = false
				placement.begin(b.type)
		"train":
			game.driver.queue(Commands.train(p, selected[0], b.type))
		"cancel":
			game.driver.queue(Commands.cancel(p, selected[0]))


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


func _tile_at(screen: Vector2) -> Variant:
	var g: Variant = ground_at(screen)
	if g == null:
		return null
	var max_t: int = game.world.map.size - 1
	return Vector2i(clampi(int(floor(g.x)), 0, max_t), clampi(int(floor(g.z)), 0, max_t))


## Screenshot demo: fixes the ghost on `cursor` regardless of the mouse.
func pin_placement(cursor: Vector2i) -> void:
	_cursor_pinned = true
	placement.update_at(game.world, game.local_player, cursor)


func _builders() -> Array:
	var out: Array = []
	for id in selected:
		var e: Entity = game.world.get_entity(id)
		if e != null and e.kind == "unit" and Defs.unit_def(e.type).get("builder", false):
			out.append(id)
	return out


func _place(screen: Vector2, keep: bool) -> void:
	var t: Variant = _tile_at(screen)
	if t == null:
		return
	placement.update_at(game.world, game.local_player, t)
	if not placement.valid:
		return
	game.driver.queue(Commands.build(game.local_player, _builders(), placement.type, placement.top_left))
	if not keep:
		placement.cancel()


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
			var id := OrderLogic.left_click_pick(world, player, Vector2(g.x, g.z))
			if id >= 0:
				ids = [id]
	if additive and ids.is_empty():
		return
	_set_selection(OrderLogic.merge_selection(world, selected, ids, additive))


func _right_click(screen: Vector2) -> void:
	if selected.is_empty():
		return
	var g: Variant = ground_at(screen)
	if g == null:
		return
	var world: World = game.world
	var tile: Vector2i = _tile_at(screen)
	var clicked := OrderLogic.right_click_target(world, Vector2(g.x, g.z), game.local_player)
	var cmd := OrderLogic.order_for_right_click(world, game.local_player, selected, clicked, tile)
	if not cmd.is_empty():
		game.driver.queue(cmd)


func _set_selection(ids: Array) -> void:
	selected = ids
	game.entity_view.set_selected(selected)
	if placement != null and placement.active() and _builders().is_empty():
		placement.cancel()
