class_name EndOverlay
extends Control
## Full-screen "Victory" / "Defeat" card shown once world.winner != -1, or "Draw" when
## every player is defeated.

var world: World
var player := 0

var _title: Label
var _sub: Label
var _shown := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.03, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.panel(UiStyle.PANEL_BG, 10, 36))
	card.custom_minimum_size = Vector2(460, 0)
	center.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(col)
	_title = UiStyle.label("", 64)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	_sub = UiStyle.label("", 18, UiStyle.TEXT_DIM)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_sub)
	var again := Button.new()
	again.text = "Play again"
	again.custom_minimum_size = Vector2(220, 48)
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.focus_mode = Control.FOCUS_NONE
	again.add_theme_font_size_override("font_size", 20)
	var n := UiStyle.panel(UiStyle.SLOT_BG, 6, 8)
	n.border_color = UiStyle.ACCENT
	var h := UiStyle.panel(UiStyle.SLOT_HOVER, 6, 8)
	h.border_color = UiStyle.ACCENT
	h.set_border_width_all(2)
	again.add_theme_stylebox_override("normal", n)
	again.add_theme_stylebox_override("hover", h)
	again.add_theme_stylebox_override("pressed", h)
	again.add_theme_color_override("font_color", UiStyle.TEXT)
	again.add_theme_color_override("font_hover_color", UiStyle.ACCENT)
	again.pressed.connect(_play_again)
	col.add_child(again)


## "Victory" / "Defeat" once someone has won, "Draw" when every player fell at once, else "".
static func result_for(w: World, p: int) -> String:
	if w.winner != -1:
		return "Victory" if w.winner == p else "Defeat"
	if w.is_draw():
		return "Draw"
	return ""


func _process(_delta: float) -> void:
	if world == null or _shown:
		return
	var r := result_for(world, player)
	if r == "Draw":
		show_draw()
	elif r != "":
		show_result(r == "Victory")


func show_result(won: bool) -> void:
	_shown = true
	visible = true
	_title.text = "Victory" if won else "Defeat"
	_title.add_theme_color_override("font_color", UiStyle.ACCENT if won else UiStyle.BAD)
	_sub.text = "Every enemy building has fallen." if won else "All your buildings were destroyed."


func show_draw() -> void:
	_shown = true
	visible = true
	_title.text = "Draw"
	_title.add_theme_color_override("font_color", UiStyle.TEXT)
	_sub.text = "Every side lost its last building at the same moment."


func _play_again() -> void:
	get_tree().reload_current_scene()
