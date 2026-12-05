extends TestCase


func test_stacked_units_spread_apart() -> void:
	var w := World.new(GameMap.new(30), 1)
	var ids: Array = []
	for i in 5:
		ids.append(w.spawn_unit(0, "militia", Vector2i(10, 10)).id)
	for t in 60:
		w.step([])
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			assert_true(Fx.dist(w.get_entity(ids[i]).pos, w.get_entity(ids[j]).pos) >= 500)


func test_never_pushed_into_water() -> void:
	var w := World.new(GameMap.new(30), 1)
	for x in 30:
		w.map.set_terrain(Vector2i(x, 11), GameMap.WATER)
	for i in 6:
		w.spawn_unit(0, "militia", Vector2i(10, 10))
	for t in 60:
		w.step([])
	for e in w.entities.values():
		assert_true(w.map.is_passable(Fx.to_tile(e.pos)))


func test_separation_deterministic() -> void:
	var make := func() -> int:
		var w := World.new(GameMap.new(30), 1)
		for i in 8:
			w.spawn_unit(0, "militia", Vector2i(10, 10))
		for t in 40:
			w.step([])
		return w.state_hash()
	assert_eq(make.call(), make.call())


func test_gatherers_still_deliver_with_separation() -> void:
	var w := MatchSetup.create(21)
	var sched := Replay.sample_schedule(w)
	for t in 2400:
		w.step(sched.get(t, []))
	assert_true(w.stock[0].scrap > 150)  # replay spends 50 scrap on salvage_tools at tick 1200
	assert_true(w.stock[1].food > 200)


func test_harvester_pushed_out_of_adjacency_returns() -> void:
	var w := World.new(GameMap.new(30), 1)
	w.spawn_building(0, "hub", Vector2i(2, 2))
	var s := w.spawn_resource("scrap_heap", Vector2i(10, 10))
	var u := w.spawn_unit(0, "scavenger", Vector2i(9, 10))
	u.order = "gather"
	u.target_id = s.id
	u.gather_res = "scrap"
	u.gather_state = "harvesting"
	u.pos = Vector2i(8999, 10500)  # one tile west edge: just outside the ring
	u.tile = Fx.to_tile(u.pos)
	assert_true(not Gathering.adjacent(u, s))
	w.step([])
	assert_eq(u.gather_state, "to_resource")
	for t in 60:
		w.step([])
	assert_eq(u.gather_state, "harvesting")


func test_builder_pushed_out_of_ring_keeps_building() -> void:
	var w := World.new(GameMap.new(30), 1)
	var b := w.spawn_building(0, "farm", Vector2i(10, 10), false)
	var u := w.spawn_unit(0, "scavenger", Vector2i(9, 10))
	u.order = "build"
	u.target_id = b.id
	u.pos = Vector2i(8999, 10500)
	u.tile = Fx.to_tile(u.pos)
	w.step([])
	assert_eq(u.order, "build")
	for t in 60:
		w.step([])
	assert_eq(u.order, "build")
	assert_true(b.progress > 0)


func test_six_builders_finish_farm_and_gather() -> void:
	var w := World.new(GameMap.new(40), 1)
	w.spawn_building(0, "hub", Vector2i(5, 5))
	var ids: Array = []
	for i in 6:
		ids.append(w.spawn_unit(0, "scavenger", Vector2i(18 + i % 3, 16 + i / 3)).id)
	w.stock[0]["scrap"] = 1000
	w.step([Commands.build(0, ids, "farm", Vector2i(20, 20))])
	for t in 600:
		w.step([])
		for id in ids:
			var o: String = w.get_entity(id).order
			var done := false
			for e in w.entities.values():
				if e.type == "farm" and e.complete:
					done = true
			assert_true(o == "build" or done, "builder %d idle before completion at tick %d" % [id, t])
