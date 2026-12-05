extends TestCase


func _w() -> World:
	return World.new(GameMap.new(20), 2)


func test_base_values_unchanged() -> void:
	var w := _w()
	assert_eq(Stats.unit(w, 0, "militia", "attack"), 6)
	assert_eq(Stats.building(w, 0, "watchtower", "range"), 7000)
	assert_eq(Stats.unit(w, 0, "scavenger", "gather_ticks"), 40)


func test_add_then_pct_per_owner() -> void:
	var w := _w()
	w.grant_research(0, "salvage_tools")
	w.grant_research(0, "pack_frames")
	assert_eq(Stats.unit(w, 0, "scavenger", "gather_ticks"), 30)
	assert_eq(Stats.unit(w, 0, "scavenger", "carry"), 15)
	assert_eq(Stats.unit(w, 1, "scavenger", "gather_ticks"), 40)


func test_tag_matching() -> void:
	assert_true(Stats.matches("unit", "militia", "infantry"))
	assert_true(Stats.matches("unit", "crossbow", "military"))
	assert_false(Stats.matches("unit", "scavenger", "military"))
	assert_true(Stats.matches("building", "wall", "defense"))


func test_stat_floors() -> void:
	var w := _w()
	w.grant_research(0, "salvage_tools")
	assert_true(Stats.unit(w, 0, "scavenger", "gather_ticks") >= 1)
	assert_eq(Stats._floor("gather_ticks", -5), 1)
	assert_eq(Stats._floor("speed", 0), 1)
	assert_eq(Stats._floor("cooldown", -1), 1)
	assert_eq(Stats._floor("armor", -3), 0)
	assert_eq(Stats._floor("range", -3), 0)


func test_neutral_and_invalid_owner_use_base() -> void:
	var w := _w()
	w.grant_research(0, "honed_edges")
	assert_eq(Stats.unit(w, -1, "militia", "attack"), 6)
	assert_eq(Stats.unit(w, 7, "militia", "attack"), 6)
	assert_eq(Stats.unit(w, 0, "militia", "attack"), 7)
	assert_false(w.has_research(-1, "honed_edges"))
	assert_false(w.has_research(0, "nope"))
	assert_true(w.has_research(0, "honed_edges"))


func test_building_effects_and_stacking() -> void:
	var w := _w()
	w.grant_research(0, "scrap_plating")
	w.grant_research(0, "heavy_plating")
	w.grant_research(0, "fortified_walls")
	w.grant_research(0, "signal_lenses")
	assert_eq(Stats.unit(w, 0, "militia", "armor"), 3)
	assert_eq(Stats.unit(w, 0, "scavenger", "armor"), 0)
	assert_eq(Stats.building(w, 0, "wall", "armor"), 4)
	assert_eq(Stats.building(w, 0, "hub", "armor"), 1)
	assert_eq(Stats.building(w, 0, "watchtower", "range"), 9000)
	assert_eq(Stats.building(w, 0, "watchtower", "sight"), 12)
	assert_eq(Stats.building(w, 0, "watchtower", "armor"), 3)


func test_revoke_then_grant_refreshes_effects() -> void:
	var w := _w()
	w.grant_research(0, "honed_edges")
	assert_eq(Stats.unit(w, 0, "militia", "attack"), 7)
	w.revoke_research(0, "honed_edges")
	w.grant_research(0, "scrap_plating")
	assert_eq(Stats.unit(w, 0, "militia", "attack"), 6)
	assert_eq(Stats.unit(w, 0, "militia", "armor"), 2)
	w.grant_research(-1, "honed_edges")
	w.grant_research(0, "nope")
	assert_false(w.has_research(0, "nope"))


func test_cache_follows_new_research() -> void:
	var w := _w()
	assert_eq(Stats.unit(w, 0, "crossbow", "range"), 5000)
	w.grant_research(0, "tension_strings")
	assert_eq(Stats.unit(w, 0, "crossbow", "range"), 6000)
	assert_eq(Stats.unit(w, 0, "crossbow", "attack"), 6)


func test_researched_in_state_hash() -> void:
	var w := _w()
	var h0 := w.state_hash()
	w.grant_research(1, "honed_edges")
	assert_ne(w.state_hash(), h0)
