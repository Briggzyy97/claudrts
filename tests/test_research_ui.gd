extends TestCase
## Command card research buttons, effect text and the Workshop build button.


# ids: 1 hub, 2 workshop A, 3 workshop B, 4 scavenger
func _w() -> World:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	w.spawn_building(0, "workshop", Vector2i(8, 1))
	w.spawn_building(0, "workshop", Vector2i(12, 1))
	w.spawn_unit(0, "scavenger", Vector2i(6, 6))
	w.step([])
	return w


func _rich(w: World) -> void:
	for r in Defs.RESOURCES:
		w.stock[0][r] = 5000


func _summary(buttons: Array) -> Array:
	return buttons.map(func(x): return [x.hotkey, x.action, x.type])


func test_hub_card_trains_then_researches_in_key_order() -> void:
	var b := CommandCard.buttons_for(_w(), 0, [1])
	assert_eq(b.map(func(x): return x.hotkey), ["Q", "W", "E", "R"])
	assert_eq(_summary(b), [["Q", "train", "scavenger"], ["W", "research", "salvage_tools"],
			["E", "research", "pack_frames"], ["R", "research", "irrigation_ditches"]])
	assert_eq(b[1], {"action": "research", "type": "salvage_tools", "hotkey": "W", "enabled": true})


func test_workshop_card_lists_its_researches_q_to_s() -> void:
	var w := _w()
	_rich(w)
	var b := CommandCard.buttons_for(w, 0, [2])
	assert_eq(b.map(func(x): return x.type), Defs.building_def("workshop")["researches"])
	assert_eq(b.map(func(x): return x.hotkey), ["Q", "W", "E", "R", "A", "S"])


func test_researched_item_hidden_and_keys_stay_stable() -> void:
	var w := _w()
	w.grant_research(0, "salvage_tools")
	var b := CommandCard.buttons_for(w, 0, [1])
	assert_eq(_summary(b), [["Q", "train", "scavenger"], ["E", "research", "pack_frames"],
			["R", "research", "irrigation_ditches"]])
	assert_true(CommandCard.button_for_key(b, "W").is_empty(), "researched slot left unused")


func test_prerequisite_locked_item_disabled_with_reason() -> void:
	var w := _w()
	_rich(w)
	var heavy := CommandCard.button_for_key(CommandCard.buttons_for(w, 0, [2]), "E")
	assert_eq(heavy.type, "heavy_plating")
	assert_false(heavy.enabled)
	assert_eq(heavy.reason, "Requires Scrap Plating")
	assert_true(CommandCard.tooltip_of(heavy).contains("Requires Scrap Plating"))
	w.grant_research(0, "scrap_plating")
	var b := CommandCard.buttons_for(w, 0, [2])
	heavy = CommandCard.button_for_key(b, "E")  # key stays put when scrap_plating (W) is done
	assert_eq([heavy.type, heavy.enabled, heavy.has("reason")], ["heavy_plating", true, false])


func test_research_queued_elsewhere_is_disabled() -> void:
	var w := _w()
	_rich(w)
	w.step([Commands.research(0, 2, "scrap_plating")])
	var other := CommandCard.button_for_key(CommandCard.buttons_for(w, 0, [3]), "W")
	assert_eq([other.type, other.enabled, other.reason], ["scrap_plating", false, "Researching"])
	var own := CommandCard.buttons_for(w, 0, [2])
	assert_eq(CommandCard.button_for_key(own, "W").reason, "Researching")
	assert_eq(CommandCard.button_for_key(own, "X").action, "cancel")
	assert_eq(CommandCard.button_for_key(own, "X").type, "scrap_plating")


func test_research_disabled_when_unaffordable_or_queue_full() -> void:
	var w := _w()
	w.stock[0]["scrap"] = 10
	var b := CommandCard.buttons_for(w, 0, [1])
	assert_eq([b[1].enabled, b[1].reason], [false, "Not enough resources"])
	_rich(w)
	for i in Defs.QUEUE_MAX:
		w.step([Commands.train(0, 1, "scavenger")])
	b = CommandCard.buttons_for(w, 0, [1])
	assert_eq([b[1].enabled, b[1].reason], [false, "Queue full"])
	assert_eq(CommandCard.button_for_key(b, "X").action, "cancel")


func test_multi_workshop_research_goes_to_shortest_queue() -> void:
	var w := _w()
	_rich(w)
	w.step([Commands.research(0, 2, "honed_edges")])
	var b := CommandCard.button_for_key(CommandCard.buttons_for(w, 0, [2, 3]), "W")
	assert_eq(b.type, "scrap_plating")
	assert_eq(CommandCard.command_for(w, 0, [2, 3], b), Commands.research(0, 3, "scrap_plating"))


func test_workshop_build_button_on_z() -> void:
	var w := _w()
	var b := CommandCard.buttons_for(w, 0, [4])
	assert_eq(CommandCard.button_for_key(b, "Z"), {"action": "build", "type": "workshop", "hotkey": "Z", "enabled": true})
	assert_eq(CommandCard.cost_of(CommandCard.button_for_key(b, "Z")), {"scrap": 150})


func test_effect_text_generated_from_effects() -> void:
	assert_eq(CommandCard.effect_lines("scrap_plating"), ["+1 armor for military units"])
	assert_eq(CommandCard.effect_lines("salvage_tools"), ["−25% gather time for workers"])
	assert_eq(CommandCard.effect_lines("signal_lenses"), ["+2 range for watchtowers", "+2 sight for watchtowers"])
	assert_eq(CommandCard.effect_lines("irrigation_ditches"), ["+100 food for new farms"])
	assert_eq(CommandCard.effect_lines("tension_strings"), ["+1 range for ranged units", "+1 attack for ranged units"])


func test_research_tooltip_title_and_cost() -> void:
	var b: Dictionary = CommandCard.buttons_for(_w(), 0, [1])[1]
	assert_eq(CommandCard.title_of(b), "Salvage Tools")
	assert_eq(CommandCard.cost_of(b), {"food": 100, "scrap": 50})
	var tip := CommandCard.tooltip_of(b)
	assert_true(tip.begins_with("Research Salvage Tools  [W]"), tip)
	assert_true(tip.contains("−25% gather time for workers"), tip)


func test_status_text_shows_research_progress() -> void:
	var w := _w()
	_rich(w)
	w.step([Commands.research(0, 2, "honed_edges")])
	for i in 280:
		w.step([])
	var ws := w.get_entity(2)
	assert_eq(SelectionPanel._status_text(w, 0, ws), "Researching Honed Edges · %d%%" % (100 * ws.train_timer / 700))
	assert_eq(SelectionPanel._status_text(w, 0, ws), "Researching Honed Edges · 40%")
