extends TestCase
## Enclave view logic: rail right-click, enclave selection, command card, panel
## status text, capture bars and the HUD rail indicator.


# ids: 1 hub (2,2) p0, 2 rail_clan enclave (20,20) p0, 3 militia p0 near the hub,
# 4 militia p0 far from every station
func _rail_world(active := true) -> World:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(2, 2))
	w.spawn_building(0, "rail_clan", Vector2i(20, 20))
	w.spawn_unit(0, "militia", Vector2i(6, 6))  # 2 tiles from the hub footprint
	w.spawn_unit(0, "militia", Vector2i(12, 34))
	if active:
		w.trait_paid[0]["trait_rail_clan"] = true
		w.grant_research(0, "trait_rail_clan")
	return w


func test_rail_right_click_on_other_station_is_rail() -> void:
	var w := _rail_world()
	var c := OrderLogic.order_for_right_click(w, 0, [3, 4], 2, Vector2i(21, 21))
	assert_eq(c, [Commands.rail(0, [3], 2), Commands.move(0, [4], Vector2i(21, 21))], "only the unit near a station boards")
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3], 2, Vector2i(21, 21)), [Commands.rail(0, [3], 2)])
	var d := w.spawn_unit(0, "militia", Vector2i(6, 7))  # id 5, also near the hub
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3, d.id], 2, Vector2i(21, 21)), [Commands.rail(0, [3, 5], 2)])


func test_rail_on_cooldown_falls_back_to_move() -> void:
	var w := _rail_world()
	w.rail_ready_at[0] = w.tick + 5
	var c: Dictionary = OrderLogic.order_for_right_click(w, 0, [3], 2, Vector2i(21, 21))[0]
	assert_eq(c, Commands.move(0, [3], Vector2i(21, 21)))
	w.rail_ready_at[0] = w.tick
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3], 2, Vector2i(21, 21))[0].type, "rail", "ready exactly now")


func test_rail_trait_inactive_falls_back_to_move() -> void:
	var w := _rail_world(false)
	var c: Dictionary = OrderLogic.order_for_right_click(w, 0, [3], 2, Vector2i(21, 21))[0]
	assert_eq(c, Commands.move(0, [3], Vector2i(21, 21)))


func test_rail_without_unit_near_another_station_moves() -> void:
	var w := _rail_world()
	var c: Dictionary = OrderLogic.order_for_right_click(w, 0, [4], 2, Vector2i(21, 21))[0]
	assert_eq(c, Commands.move(0, [4], Vector2i(21, 21)))
	# A unit near the clicked station itself does not count (needs a *different* station).
	var near_dest := w.spawn_unit(0, "militia", Vector2i(24, 20))  # id 5
	assert_eq(OrderLogic.order_for_right_click(w, 0, [near_dest.id], 2, Vector2i(21, 21))[0].type, "move")
	# Clicking the hub from beside the enclave rails the other way.
	assert_eq(OrderLogic.order_for_right_click(w, 0, [near_dest.id], 1, Vector2i(3, 3))[0], Commands.rail(0, [5], 1))


func test_rail_range_boundary_and_non_station_target() -> void:
	var w := _rail_world()
	var edge := w.spawn_unit(0, "militia", Vector2i(7, 3))  # id 5: 3 tiles east of hub (x 2..4)
	var out := w.spawn_unit(0, "militia", Vector2i(8, 3))  # id 6: 4 tiles
	assert_eq(OrderLogic.order_for_right_click(w, 0, [edge.id], 2, Vector2i(21, 21))[0].type, "rail")
	assert_eq(OrderLogic.order_for_right_click(w, 0, [out.id], 2, Vector2i(21, 21))[0].type, "move")
	var barracks := w.spawn_building(0, "barracks", Vector2i(30, 2))
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3], barracks.id, Vector2i(31, 3))[0].type, "move", "barracks is no station")
	var neutral := w.spawn_building(-1, "dam_wardens", Vector2i(30, 30))
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3], neutral.id, Vector2i(31, 31))[0].type, "move", "neutral enclave is no station")


func test_right_click_guard_attacks_but_enclaves_are_never_attacked() -> void:
	var w := _rail_world(false)
	var en := w.spawn_building(-1, "signal_keepers", Vector2i(30, 30))
	var guard := w.spawn_unit(-1, "warden", Vector2i(29, 30))
	w.make_guard(guard, en)
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3], guard.id, Vector2i(29, 30))[0], Commands.attack(0, [3], guard.id))
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3], en.id, Vector2i(31, 31))[0].type, "move")
	var foe := w.spawn_building(1, "foundry_children", Vector2i(30, 10))
	assert_eq(OrderLogic.order_for_right_click(w, 0, [3], foe.id, Vector2i(31, 11))[0].type, "move", "enemy enclave is invulnerable")


# --- selection -----------------------------------------------------------------

# ids: 1 hub p0, 2 neutral bone_riders (8,2), 3 enemy foundry (8,8), 4 neutral dam (30,30) in fog,
# 5 own militia standing inside nothing
func _sel_world() -> World:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(2, 2))
	w.spawn_building(-1, "bone_riders", Vector2i(8, 2))
	w.spawn_building(1, "foundry_children", Vector2i(8, 8))
	w.spawn_building(-1, "dam_wardens", Vector2i(30, 30))
	w.spawn_unit(0, "militia", Vector2i(5, 9))
	w.step([])
	return w


func test_left_click_selects_visible_enclave_of_any_owner() -> void:
	var w := _sel_world()
	assert_true(w.is_explored(0, Vector2i(9, 3)) and w.is_explored(0, Vector2i(9, 9)), "setup: both explored")
	assert_eq(OrderLogic.left_click_pick(w, 0, Vector2(9.5, 3.5)), 2, "neutral enclave")
	assert_eq(OrderLogic.left_click_pick(w, 0, Vector2(9.5, 9.5)), 3, "enemy enclave")
	assert_eq(OrderLogic.left_click_pick(w, 0, Vector2(31.5, 31.5)), -1, "unexplored enclave")
	assert_eq(OrderLogic.left_click_pick(w, 0, Vector2(5.5, 9.5)), 5, "own unit still picked")


func test_non_owned_enclave_is_always_a_lone_selection() -> void:
	var w := _sel_world()
	assert_eq(OrderLogic.merge_selection(w, [5], [2], true), [2])
	assert_eq(OrderLogic.merge_selection(w, [2], [5], true), [5], "unit replaces neutral enclave")
	var mine := w.spawn_building(0, "bone_riders", Vector2i(14, 2))  # same type, own
	assert_eq(OrderLogic.merge_selection(w, [mine.id], [2], true), [2], "no mixing own and neutral")
	assert_eq(OrderLogic.merge_selection(w, [2], [mine.id], true), [mine.id])


# --- command card --------------------------------------------------------------

func _rich(w: World) -> void:
	for r in Defs.RESOURCES:
		w.stock[0][r] = 5000


func test_card_owned_unit_enclave_research_and_gated_train() -> void:
	var w := World.new(GameMap.new(40), 2)
	var en := w.spawn_building(0, "bone_riders", Vector2i(8, 2))
	_rich(w)
	var b := CommandCard.buttons_for(w, 0, [en.id])
	assert_eq(b, [
		{"action": "train", "type": "bone_rider", "hotkey": "Q", "enabled": false, "reason": "Requires Beast Taming"},
		{"action": "research", "type": "trait_bone_riders", "hotkey": "W", "enabled": true},
	])
	assert_true(CommandCard.tooltip_of(b[0]).contains("Requires Beast Taming"))
	w.trait_paid[0]["trait_bone_riders"] = true
	w.grant_research(0, "trait_bone_riders")
	assert_eq(CommandCard.buttons_for(w, 0, [en.id]), [
		{"action": "train", "type": "bone_rider", "hotkey": "Q", "enabled": true},
	])


func test_card_owned_trait_enclave_research_only() -> void:
	var w := World.new(GameMap.new(40), 2)
	var en := w.spawn_building(0, "rail_clan", Vector2i(8, 2))
	_rich(w)
	assert_eq(CommandCard.buttons_for(w, 0, [en.id]),
			[{"action": "research", "type": "trait_rail_clan", "hotkey": "Q", "enabled": true}])
	w.trait_paid[0]["trait_rail_clan"] = true  # paid but suspended (defensive)
	var btn: Dictionary = CommandCard.buttons_for(w, 0, [en.id])[0]
	assert_eq([btn.enabled, btn.reason], [false, "Trait suspended"])


func test_card_empty_for_neutral_and_enemy_enclaves() -> void:
	var w := _sel_world()
	_rich(w)
	assert_eq(CommandCard.buttons_for(w, 0, [2]), [])
	assert_eq(CommandCard.buttons_for(w, 0, [3]), [])


func test_plain_train_buttons_keep_their_shape() -> void:
	var w := World.new(GameMap.new(40), 2)
	var b := w.spawn_building(0, "barracks", Vector2i(8, 2))
	w.stock[0] = {"food": 0, "scrap": 0, "fuel": 0, "tech": 0}
	assert_eq(CommandCard.buttons_for(w, 0, [b.id])[0],
			{"action": "train", "type": "militia", "hotkey": "Q", "enabled": false})


func test_trait_text() -> void:
	assert_eq(CommandCard.trait_text("trait_rail_clan"), "Rail Link: send up to 10 units between your stations (60 s cooldown)")
	assert_eq(CommandCard.trait_text("trait_bone_riders"), "Unlocks Bone Riders")
	assert_eq(CommandCard.trait_text("trait_foundry_children"), "Unlocks War Rigs")
	assert_eq(CommandCard.trait_text("trait_signal_keepers"), "+10 sight for enclaves")
	assert_eq(CommandCard.trait_text("trait_dam_wardens"), "−40% farm harvest time for workers")


# --- selection panel -----------------------------------------------------------

func test_panel_enclave_status_text() -> void:
	var w := World.new(GameMap.new(40), 2)
	for p in 2:
		w.visible[p].fill(1)  # everything in view for this test (no step: guards stay put)
		w.explored[p].fill(1)
	var en := w.spawn_building(-1, "bone_riders", Vector2i(10, 10))
	for i in 3:
		w.make_guard(w.spawn_unit(-1, "warden", Vector2i(9, 10 + i)), en)
	w.make_guard(w.spawn_unit(-1, "sentinel", Vector2i(13, 10)), en)
	w.spawn_unit(-1, "warden", Vector2i(30, 30))  # a neutral non-guard: not counted
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Guarded (4)")
	for id in w.sorted_ids().duplicate():
		if w.get_entity(id).kind == "unit":
			w.remove_entity(id)
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Unguarded")
	en.capture_player = 0
	en.capture_progress = Defs.CAPTURE_TICKS / 2
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Capturing · 50%")
	en.capture_progress = 0
	en.capture_player = -1
	en.owner = 0
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Owned")
	w.trait_paid[0]["trait_bone_riders"] = true
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Trait suspended")
	w.grant_research(0, "trait_bone_riders")
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Trait active")
	en.capture_player = 1
	en.capture_progress = 100
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Capturing · 25%", "enemy capturing ours")
	assert_eq(SelectionPanel.enclave_status(w, 1, en), "Capturing · 25%")


func test_panel_hides_fogged_enclave_info() -> void:
	var w := World.new(GameMap.new(40), 2)
	var en := w.spawn_building(-1, "dam_wardens", Vector2i(30, 30))
	for i in 3:
		w.make_guard(w.spawn_unit(-1, "warden", Vector2i(29, 30 + i)), en)
	en.capture_player = 1
	en.capture_progress = 200
	w.explored[0].fill(1)  # explored but not currently visible
	assert_true(ViewRules.entity_visible_to(w, 0, en), "setup: enclave shown (explored)")
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Not in view", "no guard count or capture progress through fog")
	# Footprint in view but the guards' tiles fogged: guards hidden, capture shown.
	for t in [Vector2i(30, 30), Vector2i(31, 30), Vector2i(32, 30)]:
		w.visible[0][t.y * w.map.size + t.x] = 1
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Capturing · 50%")
	w.visible[0][30 * w.map.size + 29] = 1  # one guard tile in view
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Guarded (1)")
	# An own enclave is always reported in full.
	en.owner = 0
	w.visible[0].fill(0)
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Guarded (3)")


func test_panel_never_infers_unguarded_through_fog() -> void:
	var w := World.new(GameMap.new(40), 2)
	var en := w.spawn_building(-1, "signal_keepers", Vector2i(20, 20))  # centre (21.5, 21.5)
	w.make_guard(w.spawn_unit(-1, "warden", Vector2i(27, 21)), en)  # 5.5 tiles east, fogged
	w.explored[0].fill(1)
	for y in range(19, 24):  # footprint and its ring in view, the guard's tile not
		for x in range(19, 24):
			w.visible[0][y * w.map.size + x] = 1
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Guards not in sight")
	w.remove_entity(w.sorted_ids()[-1])  # even with no guards left, the area isn't all in view
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Guards not in sight")
	w.visible[0].fill(1)
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Unguarded", "whole guard area in view")
	en.owner = 1
	w.visible[0].fill(0)
	for y in range(19, 24):
		for x in range(19, 24):
			w.visible[0][y * w.map.size + x] = 1
	assert_eq(SelectionPanel.enclave_status(w, 0, en), "Owned", "owned enclaves have no guards (capture needs them dead)")
	assert_eq(SelectionPanel.enclave_status(w, 1, en), "Owned", "owner always knows")


func test_panel_owner_text() -> void:
	assert_eq(SelectionPanel.owner_text(0, -1), "Neutral")
	assert_eq(SelectionPanel.owner_text(0, 0), "Player 1 (you)")
	assert_eq(SelectionPanel.owner_text(0, 1), "Player 2")


# --- capture bars ----------------------------------------------------------------

func test_capture_ratio_and_visibility() -> void:
	var w := _sel_world()
	var en: Entity = w.get_entity(2)
	assert_eq(ViewRules.capture_ratio(en), 0.0)
	assert_false(ViewRules.show_capture_bar(w, 0, en))
	en.capture_player = 0
	en.capture_progress = 100
	assert_eq(ViewRules.capture_ratio(en), 0.25)
	assert_true(ViewRules.show_capture_bar(w, 0, en), "visible enclave")
	var far: Entity = w.get_entity(4)
	far.capture_player = 1
	far.capture_progress = 300
	assert_false(ViewRules.show_capture_bar(w, 0, far), "fogged enclave hides its bar")
	assert_false(ViewRules.show_capture_bar(w, 0, w.get_entity(1)), "not an enclave")


func test_enclaves_never_show_health_bars() -> void:
	var w := _sel_world()
	assert_false(ViewRules.show_health_bar(w.get_entity(2), true))
	assert_true(ViewRules.show_health_bar(w.get_entity(1), true))


# --- HUD -----------------------------------------------------------------------------

func test_hud_rail_text() -> void:
	var w := _rail_world(false)
	assert_eq(Hud.rail_text(w, 0), "")
	w.trait_paid[0]["trait_rail_clan"] = true
	w.grant_research(0, "trait_rail_clan")
	assert_eq(Hud.rail_text(w, 0), "Rail ready")
	w.rail_ready_at[0] = w.tick + 460  # 23 s
	assert_eq(Hud.rail_text(w, 0), "Rail 23 s")
	w.rail_ready_at[0] = w.tick + 441  # rounds up
	assert_eq(Hud.rail_text(w, 0), "Rail 23 s")
