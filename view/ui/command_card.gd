class_name CommandCard
extends RefCounted
## Command card: pure button logic (`buttons_for`) plus the `View` presenter.

const BUILD_ORDER := ["shelter", "farm", "scrapyard", "fuel_depot", "barracks", "watchtower", "wall", "hub"]
const BUILD_KEYS := ["Q", "W", "E", "R", "A", "S", "D", "F"]
const TRAIN_KEYS := ["Q", "W", "E", "R", "A", "S", "D", "F"]
const CANCEL_KEY := "X"
## Grid slot layout: keyboard rows QWER / ASDF / ZXCV.
const SLOT_KEYS := ["Q", "W", "E", "R", "A", "S", "D", "F", "Z", "X", "C", "V"]


## Buttons for the current selection: `{action, type, hotkey, enabled}` dicts.
## Own units including a builder -> build buttons; own buildings of one type (at least
## one complete) -> their trains (+ cancel when any is queued); anything else
## (mixed, military, enemy) -> [].
static func buttons_for(world: World, player: int, selection: Array) -> Array:
	if selection.is_empty():
		return []
	var first := world.get_entity(selection[0])
	if first == null or first.owner != player:
		return []
	if first.kind == "building":
		var any_complete := false
		for id in selection:
			var b := world.get_entity(id)
			if b == null or b.kind != "building" or b.owner != player or b.type != first.type:
				return []
			any_complete = any_complete or b.complete
		if not any_complete:
			return []
		return _train_buttons(world, player, first.type, selection)
	var has_builder := false
	for id in selection:
		var e := world.get_entity(id)
		if e == null or e.kind != "unit" or e.owner != player:
			return []
		if Defs.unit_def(e.type).get("builder", false):
			has_builder = true
	if not has_builder:
		return []
	var out: Array = []
	for i in BUILD_ORDER.size():
		var t: String = BUILD_ORDER[i]
		out.append({"action": "build", "type": t, "hotkey": BUILD_KEYS[i],
				"enabled": Economy.can_afford(world, player, Defs.building_def(t)["cost"])})
	return out


static func _train_buttons(world: World, player: int, type: String, selection: Array) -> Array:
	var out: Array = []
	var trains: Array = Defs.building_def(type).get("trains", [])
	var room := train_target(world, selection) >= 0
	for i in trains.size():
		var t: String = trains[i]
		var ok := room and Economy.can_afford(world, player, Defs.unit_def(t)["cost"])
		out.append({"action": "train", "type": t, "hotkey": TRAIN_KEYS[i], "enabled": ok})
	var c := cancel_target(world, selection)
	if c >= 0:
		var q: Array = world.get_entity(c).queue
		out.append({"action": "cancel", "type": q[q.size() - 1], "hotkey": CANCEL_KEY, "enabled": true})
	return out


## Where a train order goes: the complete building with the shortest queue that still
## has room (ties: lowest id); -1 if none.
static func train_target(world: World, selection: Array) -> int:
	var best := -1
	var best_len := Defs.QUEUE_MAX
	for id in selection:
		var b := world.get_entity(id)
		if b == null or b.kind != "building" or not b.complete:
			continue
		if b.queue.size() < best_len:
			best = id
			best_len = b.queue.size()
	return best


## Where a cancel goes: the building with the longest queue (ties: lowest id); -1 if
## every queue is empty.
static func cancel_target(world: World, selection: Array) -> int:
	var best := -1
	var best_len := 0
	for id in selection:
		var b := world.get_entity(id)
		if b == null or b.kind != "building":
			continue
		if b.queue.size() > best_len:
			best = id
			best_len = b.queue.size()
	return best


## The button bound to `key` (e.g. "Q"), or {} if none.
static func button_for_key(buttons: Array, key: String) -> Dictionary:
	for b in buttons:
		if b.hotkey == key:
			return b
	return {}


static func cost_of(button: Dictionary) -> Dictionary:
	match button.get("action", ""):
		"build":
			return Defs.building_def(button.type).get("cost", {})
		"train":
			return Defs.unit_def(button.type).get("cost", {})
	return {}


static func title_of(button: Dictionary) -> String:
	if button.get("action", "") == "cancel":
		return "Cancel"
	return UiStyle.display_name(button.type)


static func tooltip_of(button: Dictionary) -> String:
	var hk: String = button.hotkey
	match button.action:
		"build":
			var d := Defs.building_def(button.type)
			var lines := ["Build %s  [%s]" % [UiStyle.display_name(button.type), hk], "Cost: " + UiStyle.cost_text(d["cost"])]
			var trains: Array = d.get("trains", [])
			if not trains.is_empty():
				lines.append("Trains: " + ", ".join(trains.map(func(t): return UiStyle.display_name(t))))
			if d.has("pop"):
				lines.append("+%d population" % d["pop"])
			if not button.enabled:
				lines.append("Not enough resources")
			return "\n".join(lines)
		"train":
			var u := Defs.unit_def(button.type)
			var lines := ["Train %s  [%s]" % [UiStyle.display_name(button.type), hk], "Cost: " + UiStyle.cost_text(u["cost"]),
					"HP %d · Attack %d · %ds" % [u["hp"], u["attack"], u["train_ticks"] / World.TICK_RATE]]
			if not button.enabled:
				lines.append("Not enough resources or queue full")
			return "\n".join(lines)
		"cancel":
			return "Cancel last %s  [%s]\nRefunds its full cost" % [UiStyle.display_name(button.type), hk]
	return ""


## One slot of the card grid. Draws title, hotkey badge and cost itself.
class Slot extends Button:
	const SIZE := Vector2(118, 54)
	var data: Dictionary = {}
	var stock: Dictionary = {}

	func _init() -> void:
		custom_minimum_size = SIZE
		focus_mode = Control.FOCUS_NONE
		mouse_filter = Control.MOUSE_FILTER_STOP
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())

	func set_data(d: Dictionary, s: Dictionary) -> void:
		if d != data:
			data = d
			disabled = d.is_empty() or not d.enabled
			tooltip_text = CommandCard.tooltip_of(d) if not d.is_empty() else ""
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not disabled else Control.CURSOR_ARROW
		stock = s
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if data.is_empty():
			draw_style_box(UiStyle.panel(UiStyle.SLOT_EMPTY, 5, 0), r)
			return
		var bg := UiStyle.SLOT_BG
		if not disabled and is_hovered():
			bg = UiStyle.SLOT_HOVER
		var sb := UiStyle.panel(bg, 5, 0)
		sb.border_color = UiStyle.ACCENT if not disabled else Color(0.5, 0.5, 0.5, 0.35)
		if data.action == "cancel":
			sb.border_color = UiStyle.BAD if not disabled else sb.border_color
		sb.set_border_width_all(2 if (not disabled and is_hovered()) else 1)
		draw_style_box(sb, r)
		var f := UiStyle.font()
		var alpha := 1.0 if not disabled else 0.45
		# Hotkey badge.
		var badge := Rect2(4, 4, 18, 18)
		draw_rect(badge, Color(UiStyle.ACCENT, 0.9 * alpha))
		draw_string(f, Vector2(badge.position.x, badge.position.y + 14), data.hotkey, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 13, Color(0.08, 0.07, 0.05))
		# Title.
		var title := CommandCard.title_of(data)
		draw_string(f, Vector2(26, 18), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - 30, 14, Color(UiStyle.TEXT, alpha))
		# Cost / subtitle.
		var cost := CommandCard.cost_of(data)
		if data.action == "cancel":
			draw_string(f, Vector2(8, size.y - 10), UiStyle.display_name(data.type), HORIZONTAL_ALIGNMENT_LEFT, size.x - 12, 13, Color(UiStyle.TEXT_DIM, alpha))
		elif not cost.is_empty():
			UiStyle.draw_cost(self, Vector2(8, size.y - 10), cost, stock, 13)
		if disabled:
			draw_rect(r, Color(0.05, 0.05, 0.06, 0.35))


## Presenter: a 4x3 grid of slots laid out by hotkey (QWER / ASDF / ZXCV).
class View extends PanelContainer:
	signal activated(button: Dictionary)

	var slots: Dictionary = {}  # hotkey -> Slot

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		add_theme_stylebox_override("panel", UiStyle.panel(Color(0, 0, 0, 0), 6, 4))
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		add_child(grid)
		for k in CommandCard.SLOT_KEYS:
			var s := CommandCard.Slot.new()
			s.pressed.connect(func(): if not s.data.is_empty(): activated.emit(s.data))
			grid.add_child(s)
			slots[k] = s

	func show_buttons(buttons: Array, stock: Dictionary) -> void:
		for k in slots:
			slots[k].set_data(CommandCard.button_for_key(buttons, k), stock)
