class_name Hud
extends PanelContainer
## Top bar with the local player's stockpile.

var world: World
var player := 0

var _label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_WIDE)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.1, 0.72)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	add_theme_stylebox_override("panel", sb)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", Color("#f2e8d0"))
	add_child(_label)


func _process(_delta: float) -> void:
	if world == null or _label == null:
		return
	_label.text = format_stock(world.stock[player])


static func format_stock(s: Dictionary) -> String:
	return "Food %d · Scrap %d · Fuel %d · Tech %d" % [s["food"], s["scrap"], s["fuel"], s["tech"]]
