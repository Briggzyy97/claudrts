extends Node3D
## Root of game.tscn: owns the World (via SimDriver) and the view nodes.

var driver: SimDriver
var local_player := 0
var world: World

@onready var map_view: MapView = $MapView
@onready var entity_view: EntityView = $EntityView
@onready var health_bars: HealthBars = $HealthBars
@onready var fog_view: FogView = $FogView
@onready var camera: RtsCamera = $RtsCamera
@onready var hud: Hud = $Ui/Hud
@onready var selection: SelectionController = $Ui/SelectionController
@onready var placement: Placement = $Placement
@onready var bottom_bar: PanelContainer = $Ui/BottomBar
@onready var selection_panel: SelectionPanel = $Ui/BottomBar/Row/SelectionPanel
@onready var end_overlay: EndOverlay = $Ui/EndOverlay

var command_card: CommandCard.View
var minimap: Minimap
var alerts := AlertLog.new()
var _alert_banner: Label
var _alert_until_ms := 0
var capture_bars: CaptureBars
var _place_hint: Label
var _hint_is_amove := false
var _raid_tick := -1  # --raid=SECONDS as a sim tick; -1 = off
var _footprints: Dictionary = {}  # building id -> [tile, footprint] whose props MapView hides
var fx_view: FxView
var fx_logic := FxLogic.new()
var _fx_events: Array = []  # gathered per sim tick, played once per frame
var _fx_slow_at := 0.0  # next smoke / capture ring refresh (seconds)
const FX_SLOW_INTERVAL := 0.25  # smoke and capture rings refresh at 4 Hz


func _ready() -> void:
	var seed := 1
	var demo_gather := false
	var demo_select := false
	var demo_fog := false
	var demo_ui := ""
	var demo_build := false
	var demo_battle := false
	var demo_research := false
	var demo_enclave := false
	var demo_minimap := false
	var demo_hud := false
	var screenshot_mode := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed = int(arg.substr("--seed=".length()))
		elif arg == "--demo-gather":
			demo_gather = true
		elif arg == "--demo-select":
			demo_select = true
		elif arg == "--demo-fog":
			demo_fog = true
		elif arg == "--demo-ui" or arg == "--demo-ui-hub" or arg == "--demo-end":
			demo_ui = arg
		elif arg == "--demo-build":
			demo_build = true
		elif arg == "--demo-battle":
			demo_battle = true
		elif arg == "--demo-research":
			demo_research = true
		elif arg == "--demo-enclave":
			demo_enclave = true
		elif arg == "--demo-minimap":
			demo_minimap = true
		elif arg == "--demo-hud":
			demo_hud = true
		elif arg.begins_with("--raid="):
			var secs := arg.substr("--raid=".length())
			if secs.is_valid_int() and int(secs) > 0:
				_raid_tick = int(secs) * World.TICK_RATE
		elif arg.begins_with("--out="):
			screenshot_mode = true
	world = MatchSetup.create(seed)
	driver = SimDriver.new(world)
	map_view.build(world.map)
	fog_view.build(world, local_player)
	entity_view.player = local_player
	entity_view.warm_meshes()
	camera.map_size = float(world.map.size)
	var hub := _find_hub(local_player)
	if hub != null:
		camera.look_at_ground(EntityView.to_world(Vector2(hub.pos)))
	hud.world = world
	hud.player = local_player
	capture_bars = CaptureBars.new()
	capture_bars.name = "CaptureBars"
	add_child(capture_bars)
	fx_view = FxView.new()
	fx_view.name = "FxView"
	fx_view.player = local_player
	fx_view.entity_view = entity_view
	add_child(fx_view)
	selection.game = self
	hud.idle_pressed.connect(func() -> void: selection.select_idle())
	selection.placement = placement
	_build_ui()
	if demo_gather:
		_demo_gather(screenshot_mode)
	if demo_select:
		selection._set_selection(_own_scavengers())
	if demo_fog and screenshot_mode:
		_demo_fog()
	if demo_ui != "" and screenshot_mode:
		_demo_ui(demo_ui)
	if demo_build and screenshot_mode:
		_demo_build()
	if demo_battle and screenshot_mode:
		_demo_battle()
	if demo_research and screenshot_mode:
		_demo_research()
	if demo_enclave and screenshot_mode:
		_demo_enclave()
	if demo_minimap and screenshot_mode:
		_demo_minimap()
	if demo_hud and screenshot_mode:
		_demo_hud()
	# Effects start now: demo fast-forwards above are not replayed as a burst.
	fx_logic.diff(world, local_player)
	driver.on_tick = func() -> void: _fx_events.append_array(fx_logic.diff(world, local_player))
	_sync_view()
	if demo_select or demo_fog or demo_ui != "" or (demo_build and screenshot_mode) or (demo_research and screenshot_mode) \
			or (demo_enclave and screenshot_mode) or (demo_minimap and screenshot_mode):
		entity_view.set_selected(selection.selected)


## Sends player 0's scavengers to the scrap heap nearest their hub. Under the
## screenshot tool, also fast-forwards ~40 s of sim by stepping the driver.
func _demo_gather(fast_forward: bool) -> void:
	var hub := _find_hub(local_player)
	var best: Entity = null
	var best_d := 0
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "resource" and e.type == "scrap_heap":
			var d := Fx.dist(e.pos, hub.pos)
			if best == null or d < best_d:
				best = e
				best_d = d
	var ids := _own_scavengers()
	if best == null or ids.is_empty():
		return
	driver.queue(Commands.gather(local_player, ids, best.id))
	camera.look_at_ground(EntityView.to_world((Vector2(hub.pos) + Vector2(best.pos)) * 0.5))
	if fast_forward:
		for i in 800:
			driver.advance(driver.tick_length())


func _own_scavengers() -> Array:
	var ids: Array = []
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "unit" and e.type == "scavenger" and e.owner == local_player:
			ids.append(id)
	return ids


func _process(delta: float) -> void:
	_apply_raid()
	driver.advance(delta)
	_sync_view()


## --raid=SECONDS: once sim time first reaches SECONDS, player 1 sends six militia
## at player 0's hub (something to fight before the AI exists). Applied once.
## NOT replay-safe: the militia are spawned straight into the World from the view,
## bypassing World.step and the command stream, so a replay of the recorded commands
## will not reproduce them. Debug aid only; a real AI must act through commands (or a
## sim-side hook inside World.step).
func _apply_raid() -> void:
	if _raid_tick < 0 or world.tick < _raid_tick:
		return
	_raid_tick = -1
	for cmd in DemoSetup.raid_commands(world, 1):
		driver.queue(cmd)


func _sync_view() -> void:
	fog_view.sync()
	_sync_footprints()
	entity_view.sync(world, driver.alpha(), Time.get_ticks_msec() / 1000.0)
	health_bars.sync(world, entity_view)
	capture_bars.sync(world, entity_view, local_player)
	_sync_fx()
	selection_panel.show_selection(world, local_player, selection.selected)
	command_card.show_buttons(selection.current_buttons(), world.stock[local_player])
	_sync_alerts()
	_place_hint.visible = placement.active() or selection.attack_move_mode
	var amove_hint: bool = selection.attack_move_mode and not placement.active()
	if amove_hint:
		_place_hint.text = "Attack-move — left-click a destination   Shift: keep   Esc / right-click: cancel"
	if amove_hint != _hint_is_amove:  # restyle only when the mode flips
		_hint_is_amove = amove_hint
		if amove_hint:
			_place_hint.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
		else:
			_place_hint.remove_theme_color_override("font_color")
	if placement.active():
		var state := "" if placement.valid else "  ·  can't build here"
		_place_hint.text = "Placing %s%s   —   Left-click: place   Shift: keep placing   Right-click / Esc: cancel" % [
				UiStyle.display_name(placement.type), state]


## Plays the effect events gathered since the last frame; smoke and capture rings at 4 Hz.
func _sync_fx() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not _fx_events.is_empty():
		fx_view.play(_fx_events, world)
		_fx_events = []
	fx_view.advance(get_process_delta_time(), world)
	if now >= _fx_slow_at:
		_fx_slow_at = now + FX_SLOW_INTERVAL
		fx_view.set_smoke(fx_logic.damaged_buildings(world, local_player),
				fx_logic.working_buildings(world, local_player), world)
		fx_view.set_capture(world)


## Hides MapView props under buildings: a building's footprint is registered when the
## local player first sees it and released when the building is gone.
func _sync_footprints() -> void:
	for id in world.entities:
		if _footprints.has(id):
			continue
		var e: Entity = world.entities[id]
		if e.kind == "building" and ViewRules.entity_visible_to(world, local_player, e):
			_footprints[id] = [e.tile, e.footprint]
			map_view.set_footprint_occupied(e.tile, e.footprint, true)
	for id in _footprints.keys():
		if not world.entities.has(id):
			var fp: Array = _footprints[id]
			map_view.set_footprint_occupied(fp[0], fp[1], false)
			_footprints.erase(id)


## Raises under-attack alerts from hp changes: banner (3 s, newest replaces) + minimap ping.
func _sync_alerts() -> void:
	for a in alerts.update(world, local_player, world.tick):
		_alert_banner.text = AlertLog.banner_text(a.kind)
		_alert_banner.visible = true
		_alert_until_ms = Time.get_ticks_msec() + 3000
		minimap.ping(Vector2(a.tile) + Vector2(0.5, 0.5))
	if _alert_banner.visible and Time.get_ticks_msec() >= _alert_until_ms:
		_alert_banner.visible = false


## Centres the camera on the latest alert (Space). No-op when none yet.
func jump_to_alert() -> void:
	if alerts.latest.is_empty():
		return
	var t: Vector2i = alerts.latest.tile
	camera.look_at_ground(Vector3(t.x + 0.5, 0.0, t.y + 0.5))


## Bottom bar (selection panel left, command card right) and end overlay.
func _build_ui() -> void:
	var sb := UiStyle.panel(UiStyle.PANEL_BG, 0, 14)
	sb.set_border_width_all(0)
	sb.border_width_top = 1
	bottom_bar.add_theme_stylebox_override("panel", sb)
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	command_card = CommandCard.View.new()
	command_card.size_flags_horizontal = Control.SIZE_SHRINK_END
	command_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	$Ui/BottomBar/Row.add_child(command_card)
	command_card.activated.connect(selection.activate)
	_place_hint = UiStyle.label("", 16)
	_place_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place_hint.add_theme_constant_override("outline_size", 4)
	_place_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_place_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_place_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_place_hint.offset_top = bottom_bar.offset_top - 34
	_place_hint.offset_bottom = bottom_bar.offset_top - 8
	_place_hint.visible = false
	$Ui.add_child(_place_hint)
	_alert_banner = UiStyle.label("", 22, Color(1.0, 0.4, 0.35))
	_alert_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alert_banner.add_theme_constant_override("outline_size", 5)
	_alert_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_alert_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_alert_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_alert_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_alert_banner.offset_top = 56
	_alert_banner.offset_bottom = 90
	_alert_banner.visible = false
	$Ui.add_child(_alert_banner)
	_build_minimap()
	$Ui.move_child(end_overlay, -1)
	end_overlay.world = world
	end_overlay.player = local_player


## Minimap in a framed panel, bottom-left just above the bottom bar.
func _build_minimap() -> void:
	var frame := PanelContainer.new()
	frame.name = "MinimapFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	frame.add_theme_stylebox_override("panel", UiStyle.panel(UiStyle.PANEL_BG, 6, 5))
	frame.anchor_left = 0.0
	frame.anchor_right = 0.0
	frame.anchor_top = 1.0
	frame.anchor_bottom = 1.0
	var side := Minimap.PX + 10
	frame.offset_left = 14
	frame.offset_right = 14 + side
	frame.offset_bottom = bottom_bar.offset_top - 10
	frame.offset_top = frame.offset_bottom - side
	frame.grow_vertical = Control.GROW_DIRECTION_BEGIN
	minimap = Minimap.new()
	minimap.name = "Minimap"
	minimap.world = world
	minimap.player = local_player
	minimap.camera = camera
	minimap.selection = selection
	frame.add_child(minimap)
	$Ui.add_child(frame)


## Screenshot-only UI scenes. --demo-ui: scavengers selected, placing a barracks
## on a valid spot. --demo-ui-hub: hub selected with scavengers queued.
## --demo-end: player 1's buildings removed so the victory overlay shows.
func _demo_ui(which: String) -> void:
	driver.advance(driver.tick_length())  # first step reveals the start area
	var hub := _find_hub(local_player)
	if hub == null:
		return
	var c := hub.tile + Vector2i(1, 1)
	match which:
		"--demo-ui":
			selection._set_selection(_own_scavengers())
			placement.begin("barracks")
			for r in 8:
				var spot := c + Vector2i(5 + r, 0)
				if Placement.is_valid(world, local_player, "barracks", Placement.top_left_for(spot, 3)):
					selection.pin_placement(spot)
					break
			camera.look_at_ground(Vector3(c.x + 3.0, 0.0, c.y + 2.0))
		"--demo-ui-hub":
			for i in 3:
				driver.queue(Commands.train(local_player, hub.id, "scavenger"))
			for i in 110:
				driver.advance(driver.tick_length())
			selection._set_selection([hub.id])
		"--demo-end":
			for id in world.sorted_ids().duplicate():
				var e: Entity = world.entities[id]
				if e.kind == "building" and e.owner != local_player:
					world.remove_entity(id)
			driver.advance(driver.tick_length())


## Screenshot-only: player 0's scavengers build a barracks near the hub, which then
## trains two militia. Fast-forwards the driver until both exist (capped).
func _demo_build() -> void:
	driver.advance(driver.tick_length())  # first step reveals the start area
	var hub := _find_hub(local_player)
	if hub == null:
		return
	var c := hub.tile + Vector2i(1, 1)
	var spot := Vector2i(-1, -1)
	for r in 12:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := c + Vector2i(5 + dx, 4 + dy)
				if maxi(absi(dx), absi(dy)) == r and spot.x < 0 and world.can_place(local_player, "barracks", t):
					spot = t
	var scavs := _own_scavengers()
	if spot.x < 0 or scavs.is_empty():
		return
	world.stock[local_player]["scrap"] += 100  # demo top-up so two militia are affordable
	driver.queue(Commands.build(local_player, scavs, "barracks", spot))
	camera.look_at_ground(Vector3(spot.x + 1.5, 0.0, spot.y + 1.5))
	var trained := false
	for i in 6000:
		driver.advance(driver.tick_length())
		var barracks: Entity = null
		var militia := 0
		for id in world.sorted_ids():
			var e: Entity = world.entities[id]
			if e.owner != local_player:
				continue
			if e.kind == "building" and e.type == "barracks" and e.complete:
				barracks = e
			elif e.kind == "unit" and e.type == "militia":
				militia += 1
		if barracks != null and not trained:
			trained = true
			for k in 2:
				driver.queue(Commands.train(local_player, barracks.id, "militia"))
		if militia >= 2:
			break
	selection._set_selection(_own_scavengers())


## Screenshot-only: both armies at the map centre, fast-forwarded 15 s so the
## fight (and health bars) are mid-flight.
func _demo_battle() -> void:
	for cmd in DemoSetup.battle(world):
		driver.queue(cmd)
	camera.look_at_ground(Vector3(world.map.size * 0.5, 0.0, world.map.size * 0.5))
	for i in 15 * World.TICK_RATE:
		driver.advance(driver.tick_length())


## Screenshot-only: a complete Workshop beside player 0's hub, Scrap Plating already
## researched, Honed Edges ~40% through, and the Workshop selected.
func _demo_research() -> void:
	driver.advance(driver.tick_length())  # first step reveals the start area
	var hub := _find_hub(local_player)
	if hub == null:
		return
	var ws := _demo_building(local_player, "workshop", hub.tile + Vector2i(5, 0))
	if ws == null:
		return
	world.grant_research(local_player, "scrap_plating")
	world.stock[local_player]["scrap"] += 300  # demo top-up
	world.stock[local_player]["fuel"] += 150
	driver.queue(Commands.research(local_player, ws.id, "honed_edges"))
	driver.queue(Commands.research(local_player, ws.id, "tension_strings"))
	for i in 220:
		driver.advance(driver.tick_length())
	selection._set_selection([ws.id])
	camera.look_at_ground(Vector3(ws.tile.x + 1.0, 0.0, ws.tile.y + 2.0))


## Screenshot-only: near player 0's hub (placed on the nearest free explored spots)
## (a) a neutral Signal Keepers enclave with its five guards, (b) a neutral Dam Wardens enclave being captured by three militia
## (~50%), (c) an owned Bone Riders enclave with Beast Taming researched and a Bone
## Rider in training, selected; plus an owned Rail Clan (Rail Link active, so the HUD
## shows the rail indicator), a neutral Foundry, and a Bone Rider and War Rig.
func _demo_enclave() -> void:
	driver.advance(driver.tick_length())  # first step reveals the start area
	var hub := _find_hub(local_player)
	if hub == null:
		return
	var p := local_player
	var c := hub.tile + Vector2i(1, 1)
	var own := _demo_building(p, "bone_riders", c + Vector2i(5, -4))
	var rail := _demo_building(p, "rail_clan", c + Vector2i(-7, -1))
	var dam := _demo_building(-1, "dam_wardens", c + Vector2i(-1, 7))
	var sig := _demo_building(-1, "signal_keepers", c + Vector2i(7, 5))
	_demo_building(p, "shelter", c + Vector2i(-4, 3))  # population room for the demo units
	_demo_building(-1, "foundry_children", c + Vector2i(-7, -6))
	if own == null or dam == null or sig == null:
		return
	world.trait_paid[p]["trait_bone_riders"] = true
	if rail != null:
		world.trait_paid[p]["trait_rail_clan"] = true
	Traits.recompute(world)  # grants via World.grant_research
	for r in Defs.RESOURCES:
		world.stock[p][r] += 400  # demo top-up
	driver.queue(Commands.train(p, own.id, "bone_rider"))
	# (a) five guards on the signal enclave's ring
	var ring := [Vector2i(-1, 0), Vector2i(-1, 2), Vector2i(1, 3), Vector2i(3, 1), Vector2i(1, -1)]
	for i in ring.size():
		var g := _demo_unit(-1, "warden" if i % 2 == 0 else "sentinel", sig.tile + ring[i])
		if g != null:
			world.make_guard(g, sig)
	# (b) three militia standing at the dam, half way through the capture
	for i in 3:
		_demo_unit(p, "militia", dam.tile + Vector2i(-1, i))
	dam.capture_player = p
	dam.capture_progress = Defs.CAPTURE_TICKS / 2 - 12  # the capture frames add ~10 ticks
	for i in 60:
		driver.advance(driver.tick_length())
	dam.capture_progress = Defs.CAPTURE_TICKS / 2 - 12
	# Spawned after the fast-forward so they don't wander off to fight the guards.
	if rail != null:  # beside the own rail station, clear of the guards and neutral enclaves
		_demo_unit(p, "bone_rider", rail.tile + Vector2i(-1, -2))
		_demo_unit(p, "war_rig", rail.tile + Vector2i(-1, 4))
	selection._set_selection([own.id])
	if not Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--cam-height=")):
		camera.height = 19.0  # closer than the default unless the screenshot tool sets one
	camera.look_at_ground(Vector3(c.x + 0.5, 0.0, c.y + 1.5))


## Screenshot-only: three scavengers scout east, south and south-east (leaving explored
## ground and passing a neutral enclave), a
## player-1 barracks stands on that explored ground (now out of sight), a player-1
## militia is in view of a scout, two own militia are selected and an alert ping
## flashes on the enemy barracks.
func _demo_minimap() -> void:
	driver.advance(driver.tick_length())  # first step reveals the start area
	var hub := _find_hub(local_player)
	var scavs := _own_scavengers()
	if hub == null or scavs.size() < 3:
		return
	var c := hub.tile + Vector2i(1, 1)
	driver.queue(Commands.move(local_player, [scavs[0]], c + Vector2i(50, -4)))
	driver.queue(Commands.move(local_player, [scavs[1]], c + Vector2i(-4, 50)))
	driver.queue(Commands.move(local_player, [scavs[2]], c + Vector2i(18, 32)))
	var mine: Array = []
	for i in 2:
		var m := _demo_unit(local_player, "militia", c + Vector2i(-2 + i, 5))
		if m != null:
			mine.append(m.id)
	for i in 1100:  # ~55 s: the scouts walk out
		driver.advance(driver.tick_length())
	var eb := _demo_building(1 - local_player, "barracks", _explored_not_visible(local_player, c + Vector2i(26, 2)))
	var scout: Entity = world.get_entity(scavs[1])
	if scout != null:
		_demo_unit(1 - local_player, "militia", Fx.to_tile(scout.pos) + Vector2i(3, 2))
	driver.advance(driver.tick_length())
	selection._set_selection(mine)
	var look := Vector2(c) + Vector2(0.5, 2.0)
	if scout != null:
		look = Vector2(scout.pos) / 1000.0 + Vector2(6.0, -4.0)
	camera.look_at_ground(Vector3(look.x, 0.0, look.y))
	if eb != null:
		minimap.ping(Vector2(eb.pos) / 1000.0, 60.0)


## Screenshot-only HUD check: the start scavengers are idle (HUD "Idle: N"), and an
## enemy militia hits one so the under-attack
## banner and a minimap ping show.
func _demo_hud() -> void:
	driver.advance(driver.tick_length())
	alerts.update(world, local_player, world.tick)  # baseline before the damage
	var scavs := _own_scavengers()
	if scavs.is_empty():
		return
	var victim: Entity = world.get_entity(scavs[0])
	var foe := _demo_unit(1 - local_player, "militia", Fx.to_tile(victim.pos) + Vector2i(2, 0))
	if foe == null:
		return
	driver.queue(Commands.attack(1 - local_player, [foe.id], victim.id))
	for i in 120:
		driver.advance(driver.tick_length())
		if victim.hp < victim.max_hp:
			break
	driver.queue(Commands.stop(1 - local_player, [foe.id]))
	driver.advance(driver.tick_length())
	_sync_alerts()
	_alert_until_ms += 120000  # software rendering is slow: keep the banner up for the capture


func _find_hub(player: int) -> Entity:
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "building" and e.type == "hub" and e.owner == player:
			return e
	return null


## Screenshot-only scene for checking fog, scaffolds and health bars: one of every
## player-0 building around the hub, a half-built barracks, own militia/crossbows,
## a scavenger sent away (leaving explored-but-not-visible ground), ~20 s of sim,
## then a player-1 barracks + units nearby (visible) and further out (hidden), and
## some damage so health bars show.
func _demo_fog() -> void:
	var hub := _find_hub(local_player)
	if hub == null:
		return
	var c := hub.tile + Vector2i(1, 1)
	var p := local_player
	driver.advance(driver.tick_length())  # first step reveals the start area
	var shelter := _demo_building(p, "shelter", c + Vector2i(-5, -2))
	_demo_building(p, "farm", c + Vector2i(-5, 2))
	var yard := _demo_building(p, "scrapyard", c + Vector2i(3, -2))
	_demo_building(p, "fuel_depot", c + Vector2i(3, 2))
	_demo_building(p, "watchtower", c + Vector2i(1, -4))
	for i in 3:
		_demo_building(p, "wall", c + Vector2i(-3 + i, -4))
	var site := _demo_building(p, "barracks", c + Vector2i(2, 5), false)
	if site != null:
		var bt: int = Defs.building_def("barracks")["build_ticks"]
		site.progress = bt / 2
		site.hp = site.max_hp / 2
	var mine: Array = []
	for i in 2:
		mine.append(_demo_unit(p, "militia", c + Vector2i(-2 + i, 6)))
		mine.append(_demo_unit(p, "crossbow", c + Vector2i(-2 + i, 7)))
	var scavs := _own_scavengers()
	if not scavs.is_empty():
		var far := Vector2i(clampi(c.x + 22, 2, world.map.size - 3), clampi(c.y + 18, 2, world.map.size - 3))
		driver.queue(Commands.move(p, [scavs[0]], far))
	for i in 420:  # ~20 s: the scavenger walks out, leaving explored ground behind
		driver.advance(driver.tick_length())
	# Enemy presence: a barracks and two units in view, two units out of sight.
	var foe := 1 - p
	var eb := _demo_building(foe, "barracks", c + Vector2i(-6, 6))
	if eb != null:
		eb.hp = eb.max_hp * 45 / 100
	var em := _demo_unit(foe, "militia", c + Vector2i(-4, 9))
	_demo_unit(foe, "crossbow", c + Vector2i(-5, 10))
	var hidden_at := _explored_not_visible(p, c + Vector2i(11, 9))
	_demo_unit(foe, "militia", hidden_at)
	_demo_unit(foe, "militia", hidden_at + Vector2i(1, 0))
	_demo_building(foe, "watchtower", hidden_at + Vector2i(0, 2))
	# Damage for health bars.
	if em != null:
		em.hp = em.max_hp * 40 / 100
	if shelter != null:
		shelter.hp = shelter.max_hp * 70 / 100
	if yard != null:
		yard.hp = yard.max_hp * 35 / 100  # below half: smokes
	hub.queue.append("scavenger")  # a busy hub puffs light chimney smoke
	if mine.size() > 1 and mine[1] != null:
		mine[1].hp = mine[1].max_hp * 25 / 100
	if scavs.size() > 1:
		var s: Entity = world.entities[scavs[1]]
		s.hp = s.max_hp * 60 / 100
	var pick: Array = []
	for u in [mine[0], mine[2]]:
		if u != null:
			pick.append(u.id)
	selection._set_selection(pick)
	camera.look_at_ground(Vector3(c.x + 0.5, 0.0, c.y + 3.0))


func _demo_building(owner: int, type: String, near: Vector2i, complete := true) -> Entity:
	var size: int = Defs.building_def(type)["size"]
	for r in 8:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var t := near + Vector2i(dx, dy)
				var gap := 0 if type == "wall" else 1
				if _area_free(t - Vector2i(gap, gap), size + 2 * gap) and world.can_place(local_player, type, t):
					return world.spawn_building(owner, type, t, complete)
	return null


func _area_free(top_left: Vector2i, size: int) -> bool:
	for dy in size:
		for dx in size:
			if not world.map.is_passable(top_left + Vector2i(dx, dy)):
				return false
	return true


func _demo_unit(owner: int, type: String, near: Vector2i) -> Entity:
	for r in 6:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := near + Vector2i(dx, dy)
				if world.map.is_passable(t):
					return world.spawn_unit(owner, type, t)
	return null


func _explored_not_visible(player: int, near: Vector2i) -> Vector2i:
	for r in 30:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var t := near + Vector2i(dx, dy)
				if world.is_explored(player, t) and not world.is_visible(player, t) and world.map.is_passable(t):
					return t
	return near
