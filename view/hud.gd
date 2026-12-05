class_name Hud
extends PanelContainer
## Top bar with the local player's stockpile and population.

var world: World
var player := 0

var _res_labels: Dictionary = {}  # resource -> Label
var _pop_label: Label
var _rail_label: Label
var _idle_button: Button
var _idle_count := -1

signal idle_pressed


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP  # clicks on the bar never reach the world
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var sb := UiStyle.panel(UiStyle.PANEL_BG, 0, 0)
	sb.set_border_width_all(0)
	sb.border_width_bottom = 1
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 30)
	add_child(row)
	for r in Defs.RESOURCES:
		row.add_child(_stat(UiStyle.RESOURCE_COLORS[r], r.capitalize()))
		_res_labels[r] = row.get_child(row.get_child_count() - 1).get_child(1)
	row.add_child(_stat(Color(0.9, 0.85, 0.75), "Pop"))
	_pop_label = row.get_child(row.get_child_count() - 1).get_child(1)
	_rail_label = UiStyle.label("", 18, UiStyle.RESEARCH.lightened(0.35))
	_rail_label.tooltip_text = "Rail Link: right-click your Hub or an owned enclave to send units standing near another station"
	_rail_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_rail_label.visible = false
	row.add_child(_rail_label)
	_idle_button = Button.new()
	_idle_button.focus_mode = Control.FOCUS_NONE  # Space/Enter never re-trigger it
	_idle_button.add_theme_font_size_override("font_size", 18)
	_idle_button.tooltip_text = "Idle workers: . selects next, Ctrl+. selects all"
	_idle_button.pressed.connect(func() -> void: idle_pressed.emit())
	row.add_child(_idle_button)
	_set_idle_count(0)


func _stat(color: Color, tip: String) -> Control:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.tooltip_text = tip
	box.add_theme_constant_override("separation", 8)
	var sw := ColorRect.new()
	sw.color = color
	sw.custom_minimum_size = Vector2(14, 14)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(sw)
	box.add_child(UiStyle.label("", 20))
	return box


func _process(_delta: float) -> void:
	if world == null or _pop_label == null:
		return
	var s: Dictionary = world.stock[player]
	for r in _res_labels:
		_res_labels[r].text = "%s %d" % [r.capitalize(), s[r]]
	var used := Economy.pop_used(world, player)
	var cap := Economy.pop_cap(world, player)
	_pop_label.text = format_pop(used, cap)
	_pop_label.add_theme_color_override("font_color", UiStyle.BAD if used >= cap else UiStyle.TEXT)
	var idle := IdleLogic.idle_workers(world, player).size()
	if idle != _idle_count:
		_set_idle_count(idle)
	var rail := rail_text(world, player)
	_rail_label.visible = rail != ""
	if rail != "" and _rail_label.text != rail:
		_rail_label.text = rail
		_rail_label.add_theme_color_override("font_color",
				UiStyle.RESEARCH.lightened(0.35) if rail == "Rail ready" else UiStyle.TEXT_DIM)


func _set_idle_count(n: int) -> void:
	_idle_count = n
	_idle_button.text = "Idle: %d" % n
	_idle_button.disabled = n == 0
	_idle_button.modulate.a = 1.0 if n > 0 else 0.5


static func format_stock(s: Dictionary) -> String:
	return "Food %d · Scrap %d · Fuel %d · Tech %d" % [s["food"], s["scrap"], s["fuel"], s["tech"]]


static func format_pop(used: int, cap: int) -> String:
	return "Pop %d/%d" % [used, cap]



## Top-bar Rail Link indicator: "" while the trait is inactive, else "Rail ready" or
## the whole seconds (rounded up) until the next transfer.
static func rail_text(world: World, player: int) -> String:
	if not world.has_research(player, "trait_rail_clan"):
		return ""
	var left: int = world.rail_ready_at[player] - world.tick
	if left <= 0:
		return "Rail ready"
	return "Rail %d s" % ((left + World.TICK_RATE - 1) / World.TICK_RATE)
