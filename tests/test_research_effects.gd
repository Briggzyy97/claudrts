extends TestCase
## Each research effect proven through real gameplay (World.step with commands).


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


func _gather_setup(research: String) -> Array:  # [world, unit]
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(5, 5))
	w.spawn_building(1, "wall", Vector2i(35, 35))
	var u := w.spawn_unit(0, "scavenger", Vector2i(9, 6))
	var s := w.spawn_resource("scrap_heap", Vector2i(14, 6))
	if research != "":
		w.researched[0][research] = true
	w.step([Commands.gather(0, [u.id], s.id)])
	while u.gather_state != "harvesting":
		w.step([])
	return [w, u]


func test_salvage_tools_speeds_harvest() -> void:
	# 120 ticks after arriving: base 40 ticks/unit -> 3, upgraded 30 ticks/unit -> 4
	var base := _gather_setup("")
	_run(base[0], 120)
	assert_eq(base[1].carry, 3)
	var up := _gather_setup("salvage_tools")
	_run(up[0], 120)
	assert_eq(up[1].carry, 4)


func test_pack_frames_bigger_loads() -> void:
	var base := _gather_setup("")
	_run(base[0], 400)
	assert_eq(base[1].carry, 10)
	assert_eq(base[1].gather_state, "to_dropoff")
	var up := _gather_setup("pack_frames")
	_run(up[0], 400)
	assert_eq(up[1].carry, 10)
	assert_eq(up[1].gather_state, "harvesting")
	_run(up[0], 200)
	assert_eq(up[1].carry, 15)
	assert_eq(up[1].gather_state, "to_dropoff")


func test_irrigation_new_farms_250_plus_100() -> void:
	var w := World.new(GameMap.new(40), 2)
	var ws := w.spawn_building(0, "workshop", Vector2i(2, 2))
	var hub := w.spawn_building(0, "hub", Vector2i(2, 8))
	w.spawn_building(1, "wall", Vector2i(35, 35))
	w.stock[0] = {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 200}
	var old_farm := w.spawn_building(0, "farm", Vector2i(10, 10))
	assert_eq(old_farm.amount, 250)
	# irrigation is a hub research; run it through the real queue
	w.step([Commands.research(0, hub.id, "irrigation_ditches")])
	_run(w, 600)
	assert_true(w.has_research(0, "irrigation_ditches"))
	assert_eq(ws.queue.size(), 0)
	var f := w.spawn_building(0, "farm", Vector2i(15, 10), false)
	var b := w.spawn_unit(0, "scavenger", Vector2i(14, 12))
	w.step([Commands.assist(0, [b.id], f.id)])
	var guard := 0
	while not f.complete and guard < 1000:
		w.step([])
		guard += 1
	assert_true(f.complete)
	assert_eq(f.amount, 350)
	assert_eq(old_farm.amount, 250)


func _duel(attacker_type: String, target_type: String, gap: int, research: Dictionary) -> Array:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(2, 2))
	w.spawn_building(1, "hub", Vector2i(30, 30))
	for p: int in research:
		for id: String in research[p]:
			w.researched[p][id] = true
	var a := w.spawn_unit(0, attacker_type, Vector2i(5, 20))
	var t := w.spawn_unit(1, target_type, Vector2i(5 + gap, 20))
	w.step([Commands.attack(0, [a.id], t.id)])
	return [w, a, t]


func test_honed_edges_militia_damage() -> void:
	# militia vs militia: 7 - 1 = 6 per hit (base 5)
	var d := _duel("militia", "militia", 1, {0: ["honed_edges"]})
	assert_eq(d[2].hp, 45 - 6)
	_run(d[0], 40)
	assert_eq(d[2].hp, 45 - 12)


func test_plating_reduces_damage_taken() -> void:
	# scrap + heavy plating on the target: armor 1 + 1 + 1 = 3, hit 6 - 3 = 3
	var d := _duel("militia", "militia", 1, {1: ["scrap_plating", "heavy_plating"]})
	assert_eq(d[2].hp, 45 - 3)
	var s := _duel("militia", "militia", 1, {1: ["scrap_plating"]})
	assert_eq(s[2].hp, 45 - 4)


func test_tension_strings_range_and_attack() -> void:
	# crossbow range 5 -> 6 tiles; hit 5 + 1 = 6 on an armour-0 scavenger at 6 tiles
	var d := _duel("crossbow", "scavenger", 6, {0: ["tension_strings"]})
	assert_eq(d[2].hp, 25 - 6)
	assert_eq(d[1].tile, Vector2i(5, 20))
	var base := _duel("crossbow", "scavenger", 6, {})
	assert_eq(base[2].hp, 25)  # out of range: it has to walk first


func test_fortified_walls_armor() -> void:
	# militia vs wall: max(1, 6 - (2 + 2)) = 2 (base 4)
	for research: Array in [[], ["fortified_walls"]]:
		var w := World.new(GameMap.new(40), 2)
		w.spawn_building(0, "hub", Vector2i(2, 2))
		var wall := w.spawn_building(1, "wall", Vector2i(10, 20))
		for id: String in research:
			w.researched[1][id] = true
		var m := w.spawn_unit(0, "militia", Vector2i(9, 20))
		w.step([Commands.attack(0, [m.id], wall.id)])
		assert_eq(wall.hp, 900 - (2 if research.size() > 0 else 4))


func test_signal_lenses_tower_range_and_sight() -> void:
	# tower range 7 -> 9 tiles, sight 10 -> 12
	var res := {}
	for researched in [false, true]:
		var w := World.new(GameMap.new(40), 2)
		var tower := w.spawn_building(0, "watchtower", Vector2i(10, 10))
		w.spawn_building(1, "wall", Vector2i(35, 35))
		var t := w.spawn_unit(1, "scavenger", Vector2i(19, 10))  # 9 tiles away
		if researched:
			w.researched[0]["signal_lenses"] = true
		_run(w, 20)
		res[researched] = [t.hp, w.is_visible(0, Vector2i(22, 10)), w.is_visible(0, Vector2i(23, 10)),
				w.is_visible(0, Vector2i(20, 10)), w.is_visible(0, Vector2i(21, 10)), tower.id >= 0]
	assert_eq(res[false][0], 25)
	assert_eq(res[true][0], 20)
	assert_false(res[false][1])
	assert_true(res[true][1])
	assert_false(res[true][2])
	assert_true(res[false][3])
	assert_false(res[false][4])


func test_effect_applies_next_attack() -> void:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(2, 2))
	var ws := w.spawn_building(0, "workshop", Vector2i(10, 2))
	var target := w.spawn_building(1, "hub", Vector2i(20, 20))  # armor 1, 2000 hp
	w.stock[0] = {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 0}
	var m := w.spawn_unit(0, "militia", Vector2i(19, 21))
	w.step([Commands.attack(0, [m.id], target.id), Commands.research(0, ws.id, "honed_edges")])
	var hits: Array = []
	var prev := target.hp
	var total := 1
	if prev < 2000:
		hits.append([total, 2000 - prev, w.has_research(0, "honed_edges")])
	for i in 760:
		w.step([])
		total += 1
		if target.hp < prev:
			hits.append([total, prev - target.hp, w.has_research(0, "honed_edges")])
		prev = target.hp
	assert_true(hits.size() > 4)
	var saw_old := false
	var saw_new := false
	for h: Array in hits:
		assert_eq(h[1], 6 if h[2] else 5, "hit at step %d" % h[0])
		saw_old = saw_old or not h[2]
		saw_new = saw_new or h[2]
	assert_true(saw_old and saw_new)


# --- review follow-ups for Task 2 ---

func _hub_ws() -> Array:
	var w := World.new(GameMap.new(40), 2)
	var hub := w.spawn_building(0, "hub", Vector2i(2, 2))
	var ws := w.spawn_building(0, "workshop", Vector2i(10, 2))
	w.stock[0] = {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 200}
	return [w, hub, ws]


func test_train_and_research_ids_not_interchangeable() -> void:
	var a := _hub_ws()
	var w: World = a[0]
	var start: Dictionary = w.stock[0].duplicate()
	w.step([Commands.train(0, a[1].id, "pack_frames"), Commands.train(0, a[2].id, "honed_edges"),
			Commands.research(0, a[1].id, "scavenger"), Commands.research(0, a[2].id, "militia")])
	assert_eq(a[1].queue.size() + a[2].queue.size(), 0)
	assert_eq(w.stock[0], start)


func test_incomplete_workshop_cannot_research() -> void:
	var a := _hub_ws()
	var w: World = a[0]
	var ws2 := w.spawn_building(0, "workshop", Vector2i(20, 2), false)
	w.step([Commands.research(0, ws2.id, "honed_edges")])
	assert_eq(ws2.queue.size(), 0)
	assert_eq(w.stock[0].scrap, 2000)


func test_cancel_head_research_resets_timer() -> void:
	var a := _hub_ws()
	var w: World = a[0]
	var ws: Entity = a[2]
	w.step([Commands.research(0, ws.id, "scrap_plating")])
	_run(w, 300)
	assert_true(ws.train_timer > 0)
	w.step([Commands.cancel(0, ws.id)])
	assert_eq(ws.queue.size(), 0)
	assert_eq(ws.train_timer, 0)
	w.step([Commands.research(0, ws.id, "scrap_plating")])
	_run(w, 798)
	assert_false(w.has_research(0, "scrap_plating"))
	_run(w, 1)
	assert_true(w.has_research(0, "scrap_plating"))


func test_queue_max_caps_mixed_queue() -> void:
	var a := _hub_ws()
	var w: World = a[0]
	var hub: Entity = a[1]
	w.step([Commands.research(0, hub.id, "pack_frames"), Commands.train(0, hub.id, "scavenger"),
			Commands.train(0, hub.id, "scavenger"), Commands.train(0, hub.id, "scavenger"),
			Commands.train(0, hub.id, "scavenger")])
	assert_eq(hub.queue.size(), 5)
	var stock: Dictionary = w.stock[0].duplicate()
	w.step([Commands.train(0, hub.id, "scavenger"), Commands.research(0, hub.id, "salvage_tools")])
	assert_eq(hub.queue.size(), 5)
	assert_eq(w.stock[0], stock)
