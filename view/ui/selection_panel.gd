class_name SelectionPanel
extends PanelContainer
## Bottom-bar selection info. One entity: portrait, name, hp, then carry/status
## (units) or construction / production queue (buildings). Several: counts by type.

const PORTRAIT := Vector2(76, 76)
const QUEUE_SLOT := Vector2(46, 46)

var _root: Control
var _sig := "<unset>"
# Live widgets refreshed every frame (rebuilt when the selection signature changes).
var _hp_bar: ProgressBar
var _hp_text: Label
var _status: Label
var _progress: ProgressBar
var _progress_text: Label
var _queue_bar: ProgressBar


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_root = MarginContainer.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)


func show_selection(world: World, player: int, ids: Array) -> void:
	var ents: Array = []
	for id in ids:
		var e := world.get_entity(id)
		if e != null:
			ents.append(e)
	var sig := _signature(ents)
	if sig != _sig:
		_sig = sig
		_rebuild(world, player, ents)
	if ents.size() == 1:
		_refresh_single(world, player, ents[0])


static func _signature(ents: Array) -> String:
	var parts: Array = []
	for e in ents:
		parts.append("%d:%s:%d:%s:%s" % [e.id, e.type, e.owner, str(e.complete), ",".join(e.queue)])
	return ",".join(parts)


func _clear() -> void:
	for c in _root.get_children():
		_root.remove_child(c)
		c.queue_free()
	_hp_bar = null
	_hp_text = null
	_status = null
	_progress = null
	_progress_text = null
	_queue_bar = null


func _rebuild(world: World, player: int, ents: Array) -> void:
	_clear()
	if ents.is_empty():
		var c := CenterContainer.new()
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(UiStyle.label("Nothing selected — click a unit or building, or drag to box-select", 15, UiStyle.TEXT_DIM))
		_root.add_child(c)
	elif ents.size() == 1 and OrderLogic.is_enclave(ents[0]):
		_build_enclave(player, ents[0])
	elif ents.size() == 1:
		_build_single(world, player, ents[0])
	else:
		_build_multi(ents)


## Enclave: name, owner, trait name + what it does, live status (no hp: invulnerable);
## owned ones also show their research / training queue.
func _build_enclave(player: int, e: Entity) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	_root.add_child(row)
	row.add_child(_portrait(e, PORTRAIT, 26))
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 3)
	col.custom_minimum_size = Vector2(330, 0)
	row.add_child(col)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 12)
	head.add_child(UiStyle.label(UiStyle.display_name(e.type), 22, UiStyle.ACCENT))
	var owner_col: Color = UiStyle.TEAM_COLORS[e.owner].lightened(0.35) if e.owner >= 0 and e.owner < UiStyle.TEAM_COLORS.size() else UiStyle.TEXT_DIM
	var who := UiStyle.label(owner_text(player, e.owner), 15, owner_col)
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(who)
	col.add_child(head)
	col.add_child(UiStyle.label("Enclave · " + _trait_name(e.type), 15, UiStyle.RESEARCH.lightened(0.3)))
	var fx := UiStyle.label(CommandCard.trait_text(_trait_id(e.type)), 14, UiStyle.TEXT_DIM)
	fx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fx.custom_minimum_size = Vector2(330, 0)
	col.add_child(fx)
	_status = UiStyle.label("", 16)
	col.add_child(_status)
	if e.owner == player and _has_queue(e.type):
		row.add_child(_queue_column(e))


static func _trait_id(type: String) -> String:
	return "trait_" + type


static func _trait_name(type: String) -> String:
	return UiStyle.display_name(_trait_id(type))


## Live status of an enclave: guards first, then capture progress, then ownership
## and (for the viewer's own enclaves) whether its trait is active. A non-own enclave
## reveals only what the viewer can see now: "Not in view" when none of its tiles is
## visible, and only visible guards are counted.
static func enclave_status(world: World, player: int, e: Entity) -> String:
	var own := e.owner == player and player >= 0
	if not own and not _footprint_visible(world, player, e):
		return "Not in view"
	var guards := 0
	for id in world.sorted_ids():
		var g: Entity = world.entities[id]
		if g.kind == "unit" and g.owner < 0 and g.home_id == e.id and (own or ViewRules.entity_visible_to(world, player, g)):
			guards += 1
	if guards > 0:
		return "Guarded (%d)" % guards
	if e.capture_progress > 0:
		return "Capturing · %d%%" % (100 * e.capture_progress / Defs.CAPTURE_TICKS)
	if e.owner < 0:
		# Owned enclaves never have guards (capture needs them dead; no respawn once owned).
		if not _guard_area_visible(world, player, e):
			return "Guards not in sight"  # can't tell "none left" from "out of view"
		return "Unguarded"
	if own:
		var tid := _trait_id(e.type)
		if world.has_research(player, tid):
			return "Trait active"
		if world.trait_paid[player].has(tid):
			return "Trait suspended"
	return "Owned"


## Every in-map tile whose centre is within GUARD_LEASH of the enclave centre (as far
## as a guard can ever be) is currently visible to the player.
static func _guard_area_visible(world: World, player: int, e: Entity) -> bool:
	var r := Defs.GUARD_LEASH
	var c := Fx.to_tile(e.pos)
	var r2 := r * Fx.SCALE * r * Fx.SCALE
	for dy in range(-r - 1, r + 2):
		for dx in range(-r - 1, r + 2):
			var t := c + Vector2i(dx, dy)
			if not world.map.in_bounds(t):
				continue
			var d := Fx.tile_center(t) - e.pos
			if d.x * d.x + d.y * d.y <= r2 and not world.is_visible(player, t):
				return false
	return true


static func _footprint_visible(world: World, player: int, e: Entity) -> bool:
	var size := maxi(e.footprint, 1)
	for dy in size:
		for dx in size:
			if world.is_visible(player, e.tile + Vector2i(dx, dy)):
				return true
	return false


## "Neutral", "Player 1 (you)", "Player 2".
static func owner_text(viewer: int, owner: int) -> String:
	if owner < 0:
		return "Neutral"
	return "Player %d%s" % [owner + 1, " (you)" if owner == viewer else ""]


func _build_single(_world: World, _player: int, e: Entity) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	_root.add_child(row)
	row.add_child(_portrait(e, PORTRAIT, 26))
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 5)
	col.custom_minimum_size = Vector2(250, 0)
	row.add_child(col)
	col.add_child(UiStyle.label(UiStyle.display_name(e.type), 22, UiStyle.ACCENT))
	var hp := _bar(Color.GREEN, Vector2(230, 18))
	_hp_bar = hp[0]
	_hp_text = hp[1]
	col.add_child(_hp_bar)
	_status = UiStyle.label("", 15)
	col.add_child(_status)
	if e.kind == "building" and not e.complete:
		var pb := _bar(UiStyle.ACCENT, Vector2(230, 14))
		_progress = pb[0]
		_progress_text = pb[1]
		col.add_child(_progress)
	if e.kind == "building" and e.complete and _has_queue(e.type):
		row.add_child(_queue_column(e))


static func _has_queue(type: String) -> bool:
	var d := Defs.building_def(type)
	return not d.get("trains", []).is_empty() or not d.get("researches", []).is_empty()


## Ticks the queue head takes (unit train_ticks or research ticks).
static func _head_ticks(item: String) -> int:
	if Defs.RESEARCH.has(item):
		return maxi(int(Defs.RESEARCH[item]["ticks"]), 1)
	return maxi(int(Defs.unit_def(item).get("train_ticks", 1)), 1)


func _queue_column(e: Entity) -> Control:
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 5)
	var title := "Production queue" if not Defs.building_def(e.type).get("trains", []).is_empty() else "Research queue"
	col.add_child(UiStyle.label(title, 14, UiStyle.TEXT_DIM))
	var q := HBoxContainer.new()
	q.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q.add_theme_constant_override("separation", 5)
	col.add_child(q)
	for i in Defs.QUEUE_MAX:
		if i < e.queue.size() and Defs.RESEARCH.has(e.queue[i]):
			q.add_child(_research_icon(e.queue[i], QUEUE_SLOT if i > 0 else QUEUE_SLOT * 1.25, 15 if i > 0 else 18))
		elif i < e.queue.size():
			var probe := Entity.new()
			probe.kind = "unit"
			probe.type = e.queue[i]
			probe.owner = e.owner
			q.add_child(_portrait(probe, QUEUE_SLOT if i > 0 else QUEUE_SLOT * 1.25, 15 if i > 0 else 18))
		else:
			var empty := Panel.new()
			empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
			empty.custom_minimum_size = QUEUE_SLOT
			empty.size_flags_vertical = Control.SIZE_SHRINK_END
			empty.add_theme_stylebox_override("panel", UiStyle.panel(UiStyle.SLOT_EMPTY, 4, 0))
			q.add_child(empty)
	if not e.queue.is_empty():
		var head_col := UiStyle.RESEARCH if Defs.RESEARCH.has(e.queue[0]) else UiStyle.ACCENT
		var pb := _bar(head_col, Vector2(QUEUE_SLOT.x * 1.25, 8), false)
		_queue_bar = pb[0]
		_queue_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		col.add_child(_queue_bar)
	return col


func _build_multi(ents: Array) -> void:
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 8)
	_root.add_child(col)
	var noun := "buildings" if ents[0].kind == "building" else "units"
	col.add_child(UiStyle.label("%d %s selected" % [ents.size(), noun], 18, UiStyle.ACCENT))
	var counts: Dictionary = {}
	var order: Array = []
	var sample: Dictionary = {}
	for e in ents:
		if not counts.has(e.type):
			counts[e.type] = 0
			order.append(e.type)
			sample[e.type] = e
		counts[e.type] += 1
	var flow := HFlowContainer.new()
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 8)
	col.add_child(flow)
	for t in order:
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_theme_stylebox_override("panel", UiStyle.panel(UiStyle.SLOT_BG, 5, 5))
		var r := HBoxContainer.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_theme_constant_override("separation", 8)
		chip.add_child(r)
		r.add_child(_portrait(sample[t], Vector2(40, 40), 15))
		r.add_child(UiStyle.label("%s  ×%d" % [UiStyle.display_name(t), counts[t]], 17))
		flow.add_child(chip)


func _refresh_single(world: World, player: int, e: Entity) -> void:
	if _hp_bar != null:
		var ratio := float(e.hp) / float(maxi(e.max_hp, 1))
		_hp_bar.value = ratio * 100.0
		_fill(_hp_bar).bg_color = HealthBars.bar_color(ratio)
		_hp_text.text = "%d / %d" % [maxi(e.hp, 0), e.max_hp]
	if _status != null:
		_status.text = _status_text(world, player, e)
	if _progress != null and e.kind == "building" and not e.complete:
		var bt: int = Defs.building_def(e.type)["build_ticks"]
		_progress.value = 100.0 * e.progress / maxf(bt, 1)
		_progress_text.text = "%d%%" % int(_progress.value)
	if _queue_bar != null and not e.queue.is_empty():
		_queue_bar.value = 100.0 * e.train_timer / float(_head_ticks(e.queue[0]))


static func _status_text(world: World, player: int, e: Entity) -> String:
	if OrderLogic.is_enclave(e):
		var st := enclave_status(world, player, e)
		if e.owner != player or e.queue.is_empty():
			return st
		return st + " · " + _entity_status(world, player, e)
	return _entity_status(world, player, e)


static func _entity_status(world: World, player: int, e: Entity) -> String:
	var who := "" if e.owner == player else ("Enemy · " if e.owner >= 0 else "")
	if e.kind == "resource":
		return "%d remaining" % e.amount
	if e.kind == "unit":
		var s := ""
		match e.order:
			"move":
				s = "Moving"
			"gather":
				s = "Gathering " + e.gather_res if e.gather_res != "" else "Gathering"
			"build":
				s = "Building"
			"attack":
				s = "Attacking"
			_:
				s = "Idle"
		if e.carry > 0:
			s += " · carrying %d %s" % [e.carry, e.carry_res]
		return who + s
	if not e.complete:
		return who + "Under construction"
	if not e.queue.is_empty() and Defs.RESEARCH.has(e.queue[0]):
		return who + "Researching %s · %d%%" % [UiStyle.display_name(e.queue[0]), 100 * e.train_timer / _head_ticks(e.queue[0])]
	if not e.queue.is_empty():
		if e.train_timer == 0 and Economy.pop_used(world, e.owner) >= Economy.pop_cap(world, e.owner):
			return who + "Waiting for population (%d/%d)" % [Economy.pop_used(world, e.owner), Economy.pop_cap(world, e.owner)]
		var tt: int = Defs.unit_def(e.queue[0]).get("train_ticks", 1)
		return who + "Training %s · %d%%" % [UiStyle.display_name(e.queue[0]), 100 * e.train_timer / maxi(tt, 1)]
	if e.type == "farm":
		return who + "%d food left" % e.amount
	if not Defs.building_def(e.type).get("trains", []).is_empty():
		return who + "Idle · right-click ground to set rally point"
	if not Defs.building_def(e.type).get("researches", []).is_empty():
		return who + "Idle · choose a research"
	return who + "Ready"


## [ProgressBar, Label]: a flat bar with a centred value label.
func _bar(fill: Color, min_size: Vector2, with_text := true) -> Array:
	var pb := ProgressBar.new()
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pb.show_percentage = false
	pb.custom_minimum_size = min_size
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	bg.set_corner_radius_all(3)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(3)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	var l: Label = null
	if with_text:
		l = UiStyle.label("", int(min_size.y * 0.75), Color.WHITE)
		l.add_theme_constant_override("outline_size", 3)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pb.add_child(l)
	return [pb, l]


static func _fill(pb: ProgressBar) -> StyleBoxFlat:
	return pb.get_theme_stylebox("fill") as StyleBoxFlat


## Teal tile with the research's initials (distinct from team-coloured unit icons).
static func _research_icon(id: String, size: Vector2, font_size: int) -> Control:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = size
	p.size_flags_vertical = Control.SIZE_SHRINK_END
	var sb := UiStyle.panel(UiStyle.RESEARCH.darkened(0.55), 10, 0)
	sb.border_color = UiStyle.RESEARCH
	sb.set_border_width_all(2)
	p.add_theme_stylebox_override("panel", sb)
	var l := UiStyle.label(_initials(UiStyle.display_name(id)), font_size, UiStyle.RESEARCH.lightened(0.55))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


static func _initials(name: String) -> String:
	var words: PackedStringArray = name.split(" ")
	return words[0].substr(0, 2) if words.size() == 1 else words[0].substr(0, 1) + words[1].substr(0, 1)


## Team-coloured tile with the type's initials.
static func _portrait(e: Entity, size: Vector2, font_size: int) -> Control:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = size
	p.size_flags_vertical = Control.SIZE_SHRINK_END if size.y < PORTRAIT.y else Control.SIZE_SHRINK_BEGIN
	var col: Color = UiStyle.TEAM_COLORS[e.owner] if e.owner >= 0 and e.owner < UiStyle.TEAM_COLORS.size() else Color(0.5, 0.45, 0.35)
	var sb := UiStyle.panel(col.darkened(0.35), 5, 0)
	sb.border_color = col.lightened(0.25)
	sb.set_border_width_all(2)
	p.add_theme_stylebox_override("panel", sb)
	var l := UiStyle.label(_initials(UiStyle.display_name(e.type)), font_size, Color.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p
