class_name SelectionController
extends Control
## Full-screen world input layer (UI panels sit above it and stop their clicks):
## click / box select, right-click orders, building placement, command-card
## hotkeys, control groups.

const DRAG_THRESHOLD := 5.0
const DOUBLE_TAP_MS := 350  # a group number pressed twice within this centres the camera

var game: Node3D  # view/game.gd root
var selected: Array = []  # own units, own buildings of one type, or one visible enclave (any owner)
var groups := ControlGroups.new()
var placement: Placement  # set by game.gd

var attack_move_mode := false  # T pressed: next left-click on ground attack-moves
var _dragging := false
var _drag_start := Vector2.ZERO
var _drag_end := Vector2.ZERO
var _cursor_pinned := false  # screenshot demo: ghost stays where it was put
var _last_group_key := -1
var _last_group_ms := 0
var _pending_double := false  # the current left press was a double-click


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
	if attack_move_mode and not OrderLogic.has_own_military(game.world, game.local_player, selected):
		attack_move_mode = false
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
				if mb.pressed and attack_move_mode:
					_attack_move_click(mb.position, mb.shift_pressed)
				elif mb.pressed and placement != null and placement.active():
					_place(mb.position, mb.shift_pressed)
				elif mb.pressed:
					_pending_double = mb.double_click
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
					var hit: Variant = ground_at(mb.position)
					var g: Variant = null
					if hit != null:
						g = Vector2(hit.x, hit.z)
					right_click_ground(g)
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
		if attack_move_mode:
			attack_move_mode = false
		elif placement != null and placement.active():
			placement.cancel()
		else:
			_set_selection([])
		get_viewport().set_input_as_handled()
		return
	if code >= KEY_1 and code <= KEY_9:
		var n := int(code - KEY_0)
		if (k.ctrl_pressed or k.meta_pressed) and _owns_selection():
			groups.assign(n, selected)
		elif k.shift_pressed and _owns_selection():
			groups.add(n, selected, game.world)
		elif k.ctrl_pressed or k.meta_pressed or k.shift_pressed:
			pass  # a read-only (non-owned enclave) selection never goes into a group
		else:
			var ids := groups.selection_after_recall(n, game.world, selected)
			if ids != selected:
				_set_selection(ids)
			var now := Time.get_ticks_msec()
			if n == _last_group_key and now - _last_group_ms <= DOUBLE_TAP_MS:
				var c: Variant = ControlGroups.centre(game.world, groups.recall(n, game.world))
				if c != null:
					game.camera.look_at_ground(Vector3(c.x, 0.0, c.y))
				_last_group_key = -1
			else:
				_last_group_key = n
				_last_group_ms = now
		get_viewport().set_input_as_handled()
		return
	if code == KEY_SPACE and not k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed:
		game.jump_to_alert()
		get_viewport().set_input_as_handled()
		return
	if code == KEY_PERIOD and not k.alt_pressed and not k.shift_pressed:
		select_idle(k.ctrl_pressed or k.meta_pressed)
		get_viewport().set_input_as_handled()
		return
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed:
		return
	if code == KEY_T and not k.shift_pressed:
		if not OrderLogic.has_own_military(game.world, game.local_player, selected):
			return  # nothing to attack-move: leave T unconsumed
		attack_move_mode = true
		if placement != null and placement.active():
			placement.cancel()
		get_viewport().set_input_as_handled()
		return
	var key := OS.get_keycode_string(code)
	var b := CommandCard.button_for_key(current_buttons(), key)
	if not b.is_empty():
		activate(b)
		get_viewport().set_input_as_handled()


## Period / HUD Idle button: select the next idle worker after the selected single
## worker (cycling by id) and centre the camera on it; `all` selects every idle worker.
func select_idle(all: bool = false) -> void:
	attack_move_mode = false
	var ids := IdleLogic.idle_workers(game.world, game.local_player)
	if ids.is_empty():
		return
	if all:
		_set_selection(ids)
		return
	var cur := -1
	if selected.size() == 1:
		cur = selected[0]
	var id := IdleLogic.next_after(ids, cur)
	_set_selection([id])
	game.camera.look_at_ground(EntityView.to_world(Vector2(game.world.get_entity(id).pos)))


func current_buttons() -> Array:
	return CommandCard.buttons_for(game.world, game.local_player, selected)


## Runs a command-card button (from a click or its hotkey). Disabled -> no-op.
func activate(b: Dictionary) -> void:
	if not b.get("enabled", false):
		return
	var p: int = game.local_player
	match b.action:
		"build":
			attack_move_mode = false
			if placement != null:
				_cursor_pinned = false
				placement.begin(b.type)
		"train", "research", "cancel":
			var cmd := CommandCard.command_for(game.world, p, selected, b)
			if not cmd.is_empty():
				game.driver.queue(cmd)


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
	return tile_of(Vector2(g.x, g.z))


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


func _units_selected() -> Array:
	return game.world.owned_units(game.local_player, selected)


func _attack_move_click(screen: Vector2, keep: bool) -> void:
	var t: Variant = _tile_at(screen)
	if t == null:
		return
	attack_move_at(t, keep)


## T mode: attack-move the selected units to `t` (world click or minimap click).
func attack_move_at(t: Vector2i, keep: bool) -> void:
	for cmd in OrderLogic.attack_move_commands(game.world, game.local_player, selected, t):
		game.driver.queue(cmd)
	if not keep:
		attack_move_mode = false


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
	var cam: Camera3D = game.camera
	var project := func(p: Vector3) -> Vector2: return cam.unproject_position(p)
	if _drag_start.distance_to(_drag_end) >= DRAG_THRESHOLD:
		var rect := Rect2(_drag_start, _drag_end - _drag_start).abs()
		ids = OrderLogic.box_pick(world, player, rect, project)
	else:
		var g: Variant = ground_at(_drag_end)
		if g != null:
			var id := OrderLogic.left_click_pick(world, player, Vector2(g.x, g.z))
			if id >= 0:
				ids = [id]
				if _pending_double:
					# Double-click: every own unit/building of that type on screen
					# (a non-owned enclave stays a lone selection).
					var same := OrderLogic.same_type_in_rect(world, player, id, get_viewport_rect(), project)
					if not same.is_empty():
						ids = same
	_pending_double = false
	if additive and ids.is_empty():
		return
	_set_selection(OrderLogic.merge_selection(world, selected, ids, additive))


## A right-click on ground point `g` (tiles, float; null if the ray missed), from the
## world or the minimap: cancels T mode / placement, otherwise orders the selection.
func right_click_ground(g: Variant) -> void:
	if attack_move_mode:
		attack_move_mode = false
	elif placement != null and placement.active():
		placement.cancel()
	elif g != null:
		_right_click(g)


func tile_of(g: Vector2) -> Vector2i:
	var max_t: int = game.world.map.size - 1
	return Vector2i(clampi(int(floor(g.x)), 0, max_t), clampi(int(floor(g.y)), 0, max_t))


func _right_click(g: Vector2) -> void:
	if selected.is_empty():
		return
	var world: World = game.world
	var tile := tile_of(g)
	var first := world.get_entity(selected[0])
	if first != null and first.kind == "building":
		for cmd in OrderLogic.rally_commands(world, game.local_player, selected, tile):
			game.driver.queue(cmd)
		return
	var clicked := OrderLogic.right_click_target(world, g, game.local_player)
	for cmd in OrderLogic.order_for_right_click(world, game.local_player, selected, clicked, tile):
		game.driver.queue(cmd)


func _owns_selection() -> bool:
	if selected.is_empty():
		return true
	var e: Entity = game.world.get_entity(selected[0])
	return e != null and e.owner == game.local_player


func _set_selection(ids: Array) -> void:
	selected = ids
	if _units_selected().is_empty():
		attack_move_mode = false
	game.entity_view.set_selected(selected)
	if placement != null and placement.active() and _builders().is_empty():
		placement.cancel()
