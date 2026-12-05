extends TestCase


func _w() -> World:
	var w := World.new(GameMap.new(40), 2)
	w.stock[0] = {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 500}
	w.stock[1] = {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 500}
	return w


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


func _put(u: Entity, t: Vector2i) -> void:
	u.tile = t
	u.pos = Fx.tile_center(t)


## Captures the enclave for `player` by parking a militia next to it for 400 ticks.
## Returns the militia (left in place).
func _capture(w: World, en: Entity, player: int) -> Entity:
	var u := w.spawn_unit(player, "militia", en.tile + Vector2i(-1, 0))
	_run(w, Defs.CAPTURE_TICKS)
	assert_eq(en.owner, player)
	return u


func _research(w: World, en: Entity, trait_type: String) -> void:
	w.step([Commands.research(en.owner, en.id, "trait_" + trait_type)])
	_run(w, int(Defs.RESEARCH["trait_" + trait_type]["ticks"]))


func test_trait_research_only_at_owned_enclave_of_that_type() -> void:
	var w := _w()
	var sig := w.spawn_building(-1, "signal_keepers", Vector2i(20, 20))
	var dam := w.spawn_building(-1, "dam_wardens", Vector2i(30, 30))
	var before: Dictionary = w.stock[0].duplicate()
	w.step([Commands.research(0, sig.id, "trait_signal_keepers")])  # neutral: not owned
	assert_eq(w.stock[0], before)
	assert_eq(sig.queue.size(), 0)
	_capture(w, sig, 0)
	w.step([Commands.research(0, sig.id, "trait_dam_wardens")])  # wrong type for this enclave
	assert_eq(w.stock[0], before)
	assert_eq(sig.queue.size(), 0)
	w.step([Commands.research(0, sig.id, "trait_signal_keepers")])
	assert_eq(sig.queue.size(), 1)
	assert_eq(w.stock[0].scrap, 2000 - 150)
	assert_eq(w.stock[0].tech, 500 - 50)
	assert_eq(dam.queue.size(), 0)


func test_signal_network_extends_enclave_sight() -> void:
	var w := _w()
	var sig := w.spawn_building(-1, "signal_keepers", Vector2i(20, 20))
	_capture(w, sig, 0)
	assert_eq(Stats.building(w, 0, "signal_keepers", "sight"), 6)
	assert_false(w.is_visible(0, Vector2i(20 + 1 + 14, 21)))
	_research(w, sig, "signal_keepers")
	assert_true(w.has_research(0, "trait_signal_keepers"))
	assert_eq(Stats.building(w, 0, "signal_keepers", "sight"), 16)
	assert_true(w.is_visible(0, Vector2i(20 + 1 + 14, 21)))


func _gather_interval(w: World, farm: Entity, u: Entity) -> int:
	w.step([Commands.gather(0, [u.id], farm.id)])
	var first := -1
	for i in 400:
		w.step([])
		if u.carry == 1 and first < 0:
			first = w.tick
		elif u.carry == 2:
			return w.tick - first
	return -1


func test_irrigation_works_speeds_farm_harvest() -> void:
	var w := _w()
	w.spawn_building(0, "hub", Vector2i(1, 1))
	var dam := w.spawn_building(-1, "dam_wardens", Vector2i(30, 30))
	var farm := w.spawn_building(0, "farm", Vector2i(6, 1))
	farm.amount = 250
	var u := w.spawn_unit(0, "scavenger", Vector2i(5, 1))
	assert_eq(_gather_interval(w, farm, u), 40)
	_capture(w, dam, 0)
	_research(w, dam, "dam_wardens")
	assert_eq(Stats.unit(w, 0, "scavenger", "farm_harvest_pct"), -40)
	u.carry = 0
	assert_eq(_gather_interval(w, farm, u), 24)
	# Non-farm harvesting is untouched, and with salvage_tools: 30 -> 18.
	w.grant_research(0, "salvage_tools")
	u.carry = 0
	assert_eq(_gather_interval(w, farm, u), 18)
	assert_eq(Stats.unit(w, 0, "scavenger", "gather_ticks"), 30)


func test_farm_harvest_pct_floors_at_minus_90() -> void:
	var w := _w()
	assert_eq(Stats.unit(w, 0, "scavenger", "farm_harvest_pct"), 0)
	w.researched[0]["trait_dam_wardens"] = true
	w._fx_version[0] += 1
	assert_eq(Stats.unit(w, 0, "scavenger", "farm_harvest_pct"), -40)


func test_losing_last_enclave_suspends_then_regrants() -> void:
	var w := _w()
	var sig := w.spawn_building(-1, "signal_keepers", Vector2i(20, 20))
	var m0 := _capture(w, sig, 0)
	_research(w, sig, "signal_keepers")
	assert_eq(Stats.building(w, 0, "signal_keepers", "sight"), 16)
	_put(m0, Vector2i(2, 2))  # P0 leaves; P1 takes it
	_capture(w, sig, 1)
	assert_false(w.has_research(0, "trait_signal_keepers"))
	assert_eq(Stats.building(w, 0, "signal_keepers", "sight"), 6)
	assert_false(w.has_research(1, "trait_signal_keepers"))  # P1 never paid
	var tech: int = w.stock[0].tech
	var m1: Entity = w.get_entity(w.sorted_ids().filter(func(i): return w.get_entity(i).owner == 1)[0])
	_put(m1, Vector2i(2, 30))  # P1 leaves; P0 retakes
	_put(m0, sig.tile + Vector2i(-1, 0))
	_run(w, Defs.CAPTURE_TICKS)
	assert_eq(sig.owner, 0)
	assert_true(w.has_research(0, "trait_signal_keepers"))
	assert_eq(Stats.building(w, 0, "signal_keepers", "sight"), 16)
	assert_eq(w.stock[0].tech, tech)  # no payment


func test_second_enclave_of_type_keeps_trait_active() -> void:
	var w := _w()
	var a := w.spawn_building(-1, "signal_keepers", Vector2i(10, 10))
	var b := w.spawn_building(-1, "signal_keepers", Vector2i(30, 30))
	var ua := _capture(w, a, 0)
	var ub := _capture(w, b, 0)
	_research(w, a, "signal_keepers")
	assert_true(w.has_research(0, "trait_signal_keepers"))
	_put(ua, Vector2i(2, 2))
	_put(ub, Vector2i(2, 36))
	var u1 := w.spawn_unit(1, "militia", a.tile + Vector2i(-1, 0))
	_run(w, Defs.CAPTURE_TICKS)
	assert_eq(a.owner, 1)
	assert_eq(b.owner, 0)
	assert_true(w.has_research(0, "trait_signal_keepers"))
	assert_true(u1.owner == 1)


func test_paid_trait_cannot_be_researched_again() -> void:
	var w := _w()
	var sig := w.spawn_building(-1, "signal_keepers", Vector2i(20, 20))
	var m0 := _capture(w, sig, 0)
	_research(w, sig, "signal_keepers")
	_put(m0, Vector2i(2, 2))
	_capture(w, sig, 1)  # suspended for P0
	assert_false(w.has_research(0, "trait_signal_keepers"))
	var before: Dictionary = w.stock[0].duplicate()
	# P0 retakes: now owned and trait active again; re-research is rejected either way.
	w.step([Commands.research(0, sig.id, "trait_signal_keepers")])  # not owner -> rejected
	assert_eq(w.stock[0], before)
	w.trait_paid[0]["trait_signal_keepers"] = true
	var dam := w.spawn_building(0, "dam_wardens", Vector2i(30, 30))
	w.trait_paid[0]["trait_dam_wardens"] = true  # paid, enclave owned, trait currently inactive
	w.step([Commands.research(0, dam.id, "trait_dam_wardens")])
	assert_eq(w.stock[0], before)
	assert_eq(dam.queue.size(), 0)


func test_farm_harvest_floor_value() -> void:
	assert_eq(Stats._floor("farm_harvest_pct", -250), -90)
	assert_eq(Stats._floor("farm_harvest_pct", -40), -40)
