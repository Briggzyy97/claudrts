class_name UiStyle
extends RefCounted
## Shared colours, panel styles and names for the command UI (view code).

const TEXT := Color("#f2e8d0")
const TEXT_DIM := Color(0.95, 0.91, 0.82, 0.55)
const ACCENT := Color("#e8b34a")
const PANEL_BG := Color(0.07, 0.075, 0.09, 0.88)
const PANEL_EDGE := Color(0.85, 0.7, 0.42, 0.35)
const SLOT_BG := Color(0.16, 0.17, 0.2, 0.95)
const SLOT_HOVER := Color(0.24, 0.26, 0.3, 1.0)
const SLOT_EMPTY := Color(0.12, 0.125, 0.14, 0.6)
const BAD := Color("#ff6b5a")
const GOOD := Color("#7ee07a")
## Research buttons and queue icons.
const RESEARCH := Color("#3fc1b0")
const RESOURCE_COLORS := {
	"food": Color("#9ccc50"),
	"scrap": Color("#b9c0c8"),
	"fuel": Color("#f0973a"),
	"tech": Color("#5cc8f0"),
}
const TEAM_COLORS := [Color("#3a7bd5"), Color("#d5533a")]


static func panel(bg: Color = PANEL_BG, radius: int = 6, margin: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = PANEL_EDGE
	sb.set_border_width_all(1)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	return sb


## "fuel_depot" -> "Fuel Depot"; research ids -> their Defs name.
static func display_name(type: String) -> String:
	if Defs.RESEARCH.has(type):
		return Defs.RESEARCH[type]["name"]
	return type.replace("_", " ").capitalize()


static func label(text: String, size: int = 16, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


static func font() -> Font:
	return ThemeDB.fallback_font


## Draws "<swatch> amount" pairs left to right starting at `pos` (baseline);
## amounts the player cannot pay are drawn in BAD. Returns the end x.
static func draw_cost(ci: CanvasItem, pos: Vector2, cost: Dictionary, stock: Dictionary, size: int = 13) -> float:
	var f := font()
	var x := pos.x
	for r in Defs.RESOURCES:
		if not cost.has(r):
			continue
		var amt: int = cost[r]
		ci.draw_rect(Rect2(x, pos.y - size * 0.72, size * 0.62, size * 0.62), RESOURCE_COLORS[r])
		x += size * 0.62 + 3.0
		var col := TEXT if int(stock.get(r, 0)) >= amt else BAD
		var s := str(amt)
		ci.draw_string(f, Vector2(x, pos.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		x += f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 7.0
	return x


static func cost_text(cost: Dictionary) -> String:
	var parts: Array = []
	for r in Defs.RESOURCES:
		if cost.has(r):
			parts.append("%d %s" % [cost[r], r])
	return ", ".join(parts) if not parts.is_empty() else "free"
