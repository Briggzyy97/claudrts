extends TestCase


func _w() -> World:
	var w := World.new(GameMap.new(40), 2)
	w.stock[0] = {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 500}
	w.stock[1] = {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 500}
	w.spawn_building(0, "hub", Vector2i(2, 2))  # provides population cap
	return w


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


## Captures an enclave of `type` for player 0 and researches its trait.
func _owned_with_trait(w: World, type: String, at: Vector2i) -> Entity:
	var en := w.spawn_building(-1, type, at)
	w.spawn_unit(0, "militia", at + Vector2i(-1, 0))
	_run(w, Defs.CAPTURE_TICKS)
	assert_eq(en.owner, 0)
	w.step([Commands.research(0, en.id, "trait_" + type)])
	_run(w, int(Defs.RESEARCH["trait_" + type]["ticks"]))
	assert_true(w.has_research(0, "trait_" + type))
	return en


func test_bone_rider_trains_only_with_active_trait() -> void:
	var w := _w()
	var en := w.spawn_building(-1, "bone_riders", Vector2i(20, 20))
	w.spawn_unit(0, "militia", Vector2i(19, 20))
	_run(w, Defs.CAPTURE_TICKS)
	var before: Dictionary = w.stock[0].duplicate()
	w.step([Commands.train(0, en.id, "bone_rider")])  # owned, trait not researched
	assert_eq(en.queue.size(), 0)
	assert_eq(w.stock[0], before)
	w.step([Commands.research(0, en.id, "trait_bone_riders")])
	_run(w, 800)
	var food: int = w.stock[0].food
	var fuel: int = w.stock[0].fuel
	w.step([Commands.train(0, en.id, "bone_rider")])
	assert_eq(en.queue.size(), 1)
	assert_eq(w.stock[0].food, food - 80)
	assert_eq(w.stock[0].fuel, fuel - 40)
	_run(w, 558)
	assert_eq(_count(w, "bone_rider"), 0)
	_run(w, 3)
	assert_eq(_count(w, "bone_rider"), 1)


func _count(w: World, type: String) -> int:
	var c := 0
	for id in w.sorted_ids():
		var e: Entity = w.get_entity(id)
		if e.kind == "unit" and e.type == type:
			c += 1
	return c


func test_suspension_drops_queued_trait_units_with_refund() -> void:
	var w := _w()
	var en := _owned_with_trait(w, "bone_riders", Vector2i(20, 20))
	var food: int = w.stock[0].food
	var fuel: int = w.stock[0].fuel
	w.step([Commands.train(0, en.id, "bone_rider"), Commands.train(0, en.id, "bone_rider")])
	assert_eq(en.queue.size(), 2)
	assert_eq(w.stock[0].food, food - 160)
	_run(w, 100)
	assert_true(en.train_timer > 0)
	w.trait_paid[0].erase("trait_bone_riders")  # suspend the trait
	Traits.recompute(w)
	assert_false(w.has_research(0, "trait_bone_riders"))
	w.step([])
	assert_eq(en.queue.size(), 0)
	assert_eq(en.train_timer, 0)
	assert_eq(w.stock[0].food, food)
	assert_eq(w.stock[0].fuel, fuel)


func test_war_rig_siege_vs_buildings_only() -> void:
	var w := _w()
	var rig := w.spawn_unit(0, "war_rig", Vector2i(10, 10))
	var barracks := w.spawn_building(1, "barracks", Vector2i(12, 10))
	var hp: int = barracks.hp
	assert_eq(Defs.building_def("barracks")["armor"], 1)
	w.step([Commands.attack(0, [rig.id], barracks.id)])
	_run(w, 5)
	assert_eq(hp - barracks.hp, 29)  # 6 + 24 - 1, one hit
	var rig2 := w.spawn_unit(0, "war_rig", Vector2i(30, 30))
	var mil := w.spawn_unit(1, "militia", Vector2i(31, 30))
	var mhp: int = mil.hp
	w.step([Commands.attack(0, [rig2.id], mil.id)])
	_run(w, 5)
	assert_eq(mhp - mil.hp, 5)  # 6 - 1, siege ignored


func test_bone_rider_speed() -> void:
	var w := _w()
	var u := w.spawn_unit(0, "bone_rider", Vector2i(0, 0))
	w.step([Commands.move(0, [u.id], Vector2i(20, 0))])
	var x0: int = u.pos.x
	w.step([])
	assert_eq(u.pos.x - x0, 90)
