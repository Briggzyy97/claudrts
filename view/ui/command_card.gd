class_name CommandCard
extends RefCounted
## Command card: pure button logic (`buttons_for`) plus the `View` presenter.

const BUILD_ORDER := ["shelter", "farm", "scrapyard", "fuel_depot", "barracks", "watchtower", "wall", "hub", "workshop"]
const BUILD_KEYS := ["Q", "W", "E", "R", "A", "S", "D", "F", "Z"]
## Train buttons, then research buttons, take keys in this order (X is reserved for cancel).
const TRAIN_KEYS := ["Q", "W", "E", "R", "A", "S", "D", "F", "Z", "C", "V"]
const CANCEL_KEY := "X"
## Effect text: plural nouns for effect `match` values (types or tags).
const MATCH_NAMES := {
	"worker": "workers", "military": "military units", "infantry": "infantry", "ranged": "ranged units",
	"defense": "walls and towers", "farm": "farms", "watchtower": "watchtowers",
}
const STAT_NAMES := {"gather_ticks": "gather time", "carry": "carry capacity", "cooldown": "attack cooldown",
	"farm_harvest_pct": "farm harvest time"}
## Grid slot layout: keyboard rows QWER / ASDF / ZXCV.
const SLOT_KEYS := ["Q", "W", "E", "R", "A", "S", "D", "F", "Z", "X", "C", "V"]


## Buttons for the current selection: `{action, type, hotkey, enabled}` dicts (research
## buttons add `reason` when disabled; train buttons add it only when locked by the
## building's `trains_require` trait). Own units including a builder -> build buttons;
## own buildings of one type (at least one complete) -> their trains, then their
## researches not yet done (+ cancel when any is queued); anything else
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
	var req: String = Defs.building_def(type).get("trains_require", "")
	var locked := req != "" and not world.has_research(player, req)
	for i in trains.size():
		var t: String = trains[i]
		if locked:
			out.append({"action": "train", "type": t, "hotkey": TRAIN_KEYS[i], "enabled": false,
					"reason": "Requires " + UiStyle.display_name(req)})
			continue
		var ok := room and Economy.can_afford(world, player, Defs.unit_def(t)["cost"])
		out.append({"action": "train", "type": t, "hotkey": TRAIN_KEYS[i], "enabled": ok})
	var queued := queued_research(world, player)
	var researches: Array = Defs.building_def(type).get("researches", [])
	for i in researches.size():
		var id: String = researches[i]
		var k := trains.size() + i  # stable: a researched item leaves its key unused
		if k >= TRAIN_KEYS.size():
			break
		if world.has_research(player, id):
			continue
		var reason := research_block_reason(world, player, id, room, queued)
		var btn := {"action": "research", "type": id, "hotkey": TRAIN_KEYS[k], "enabled": reason == ""}
		if reason != "":
			btn["reason"] = reason
		out.append(btn)
	var c := cancel_target(world, selection)
	if c >= 0:
		var q: Array = world.get_entity(c).queue
		out.append({"action": "cancel", "type": q[q.size() - 1], "hotkey": CANCEL_KEY, "enabled": true})
	return out


## Why research `id` can't be queued now ("" = it can). `room`: some selected
## building has queue space. `queued`: the player's queued research ids (see queued_research).
static func research_block_reason(world: World, player: int, id: String, room: bool, queued: Dictionary) -> String:
	var def: Dictionary = Defs.RESEARCH[id]
	if queued.has(id):
		return "Researching"
	if def.has("trait") and world.trait_paid[player].has(id):
		return "Trait suspended"  # paid, currently inactive
	for req: String in def["requires"]:
		if not world.has_research(player, req):
			return "Requires " + UiStyle.display_name(req)
	if not room:
		return "Queue full"
	if not Economy.can_afford(world, player, def["cost"]):
		return "Not enough resources"
	return ""


## The research ids queued in any of the player's buildings, as a set (one scan).
static func queued_research(world: World, player: int) -> Dictionary:
	var out := {}
	for eid in world.sorted_ids():
		var e := world.get_entity(eid)
		if e.kind == "building" and e.owner == player:
			for q: String in e.queue:
				if Defs.RESEARCH.has(q):
					out[q] = true
	return out


## The sim command a train / research / cancel button issues for this selection
## ({} for build buttons or when no building can take it).
static func command_for(world: World, player: int, selection: Array, button: Dictionary) -> Dictionary:
	match button.get("action", ""):
		"train":
			var t := train_target(world, selection)
			if t >= 0:
				return Commands.train(player, t, button.type)
		"research":
			var t := train_target(world, selection)
			if t >= 0:
				return Commands.research(player, t, button.type)
		"cancel":
			var c := cancel_target(world, selection)
			if c >= 0:
				return Commands.cancel(player, c)
	return {}


## Human-readable lines for a research's effects, e.g. "+1 armor for military units".
static func effect_lines(id: String) -> Array:
	var out: Array = []
	for fx: Dictionary in Defs.RESEARCH.get(id, {}).get("effects", []):
		var stat: String = fx["stat"]
		var who: String = MATCH_NAMES.get(fx["match"], UiStyle.display_name(fx["match"]).to_lower() + "s")
		if fx["match"] == "farm" and stat == "food":
			who = "new farms"  # the bonus applies to farms built after the research
		var parts: Array = []
		var add: int = fx.get("add", 0)
		var pct: int = fx.get("pct", 0)
		if add != 0 and stat.ends_with("_pct"):  # percentage stats: the add is already a percent
			parts.append(_signed(add) + "%")
		elif add != 0:
			parts.append(_signed(add / 1000 if stat == "range" and add % 1000 == 0 else add))
		if pct != 0:
			parts.append(_signed(pct) + "%")
		out.append("%s %s for %s" % [" ".join(parts), STAT_NAMES.get(stat, stat), who])
	return out


static func _signed(n: int) -> String:
	return ("+%d" % n) if n >= 0 else ("−%d" % -n)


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
		"research":
			return Defs.RESEARCH.get(button.type, {}).get("cost", {})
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
				lines.append(button.get("reason", "Not enough resources or queue full"))
			return "\n".join(lines)
		"research":
			var r: Dictionary = Defs.RESEARCH[button.type]
			var lines := ["Research %s  [%s]" % [r["name"], hk], "Cost: " + UiStyle.cost_text(r["cost"])]
			if r.has("trait"):
				lines.append(trait_text(button.type))
			else:
				lines.append_array(effect_lines(button.type))
			lines.append("%ds" % (int(r["ticks"]) / World.TICK_RATE))
			if not button.enabled:
				lines.append(button.get("reason", "Unavailable"))
			return "\n".join(lines)
		"cancel":
			return "Cancel last %s  [%s]\nRefunds its full cost" % [UiStyle.display_name(button.type), hk]
	return ""


## One slot of the card grid. Draws title, hotkey badge and cost itself.
class Slot extends Button:
	const SIZE := Vector2(128, 54)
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
		elif data.action == "research" and not disabled:
			sb.border_color = UiStyle.RESEARCH
		sb.set_border_width_all(2 if (not disabled and is_hovered()) else 1)
		draw_style_box(sb, r)
		var f := UiStyle.font()
		var alpha := 1.0 if not disabled else 0.45
		# Hotkey badge.
		var badge := Rect2(4, 4, 18, 18)
		draw_rect(badge, Color(UiStyle.ACCENT, 0.9 * alpha))
		draw_string(f, Vector2(badge.position.x, badge.position.y + 14), data.hotkey, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 13, Color(0.08, 0.07, 0.05))
		# Title: 14 px, shrunk down to 11 px, or wrapped onto two 12 px lines when long.
		var title := CommandCard.title_of(data)
		var room := size.x - 30
		var tcol := Color(UiStyle.TEXT, alpha)
		var fs := 14
		while fs > 11 and f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			fs -= 1
		var cut := title.rfind(" ")
		if f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room and cut > 0:
			draw_string(f, Vector2(26, 17), title.substr(0, cut), HORIZONTAL_ALIGNMENT_LEFT, room, 12, tcol)
			draw_string(f, Vector2(8, 32), title.substr(cut + 1), HORIZONTAL_ALIGNMENT_LEFT, size.x - 12, 12, tcol)
		else:
			draw_string(f, Vector2(26, 18), title, HORIZONTAL_ALIGNMENT_LEFT, room, fs, tcol)
		# Cost / subtitle.
		var cost := CommandCard.cost_of(data)
		var reason: String = data.get("reason", "")
		if reason == "Researching" or reason == "Trait suspended" or reason.begins_with("Requires"):
			var rcol := UiStyle.RESEARCH.lightened(0.3) if reason == "Researching" else UiStyle.TEXT_DIM
			draw_string(f, Vector2(8, size.y - 8), reason, HORIZONTAL_ALIGNMENT_LEFT, size.x - 12, 12, rcol)
		elif data.action == "cancel":
			draw_string(f, Vector2(8, size.y - 10), UiStyle.display_name(data.type), HORIZONTAL_ALIGNMENT_LEFT, size.x - 12, 13, Color(UiStyle.TEXT_DIM, alpha))
		elif not cost.is_empty():
			UiStyle.draw_cost(self, Vector2(8, size.y - 8 if data.action == "research" else size.y - 10), cost, stock, 13)
		if disabled:
			draw_rect(r, Color(0.05, 0.05, 0.06, 0.35))
			if reason == "Researching":  # thin teal stripe: in progress elsewhere
				draw_rect(Rect2(0, size.y - 3, size.x, 3), Color(UiStyle.RESEARCH, 0.8))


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


## One line describing what a trait research does: custom text for traits without
## stat effects (rail / unit unlocks), else the joined effect lines.
static func trait_text(id: String) -> String:
	match id:
		"trait_rail_clan":
			return "Rail Link: send up to %d units between your stations (%d s cooldown)" % [
					Defs.RAIL_MAX_UNITS, Defs.RAIL_COOLDOWN / World.TICK_RATE]
		"trait_bone_riders":
			return "Unlocks Bone Riders"
		"trait_foundry_children":
			return "Unlocks War Rigs"
	return ", ".join(effect_lines(id))
