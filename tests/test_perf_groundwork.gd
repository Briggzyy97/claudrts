extends TestCase


func test_sorted_ids_maintained() -> void:
	var w := World.new(GameMap.new(20), 1)
	var a := w.spawn_unit(0, "scavenger", Vector2i(1, 1))
	var b := w.spawn_unit(0, "scavenger", Vector2i(2, 1))
	var c := w.spawn_unit(0, "scavenger", Vector2i(3, 1))
	w.remove_entity(b.id)
	assert_eq(w.sorted_ids(), [a.id, c.id])


func test_path_budget_per_tick() -> void:
	var w := World.new(GameMap.new(64), 1)
	var ids := []
	for i in 40:
		ids.append(w.spawn_unit(0, "scavenger", Vector2i(i % 20, i / 20)).id)
	w.step([Commands.move(0, ids, Vector2i(60, 60))])
	var computed := ids.filter(func(id): return not w.get_entity(id).path_pending).size()
	assert_eq(computed, 16)


func test_formation_spread_distinct_passable() -> void:
	var m := GameMap.new(20)
	m.set_terrain(Vector2i(10, 10), GameMap.WATER)
	var s := Formation.spread(m, Vector2i(10, 10), 9)
	assert_eq(s.size(), 9)
	assert_eq(s[0], Vector2i(10, 9))
	var seen := {}
	for t in s:
		assert_true(m.is_passable(t))
		assert_false(seen.has(t))
		seen[t] = true


func test_big_group_move_budgeted_and_spread() -> void:
	var w := World.new(GameMap.new(128), 1)
	var ids := []
	for i in 100:
		ids.append(w.spawn_unit(0, "scavenger", Vector2i(2 + i % 10, 2 + i / 10)).id)
	var durations: Array = []
	var worst := 0
	w.step([Commands.move(0, ids, Vector2i(110, 110))])
	# Plan said 2400 ticks, but the farthest unit walks ~108 diagonal tiles (2621 ticks at
	# speed 60), so 2400 cannot reach "all idle"; 3000 leaves margin.
	for t in 3000:
		var t0 := Time.get_ticks_usec()
		w.step([])
		var dt := Time.get_ticks_usec() - t0
		durations.append(dt)
		worst = maxi(worst, dt)
	# Separation pushes settled units off tile centres, so distinct tiles no longer holds;
	# the group still ends spread out (no two units closer than 500 milli-tiles).
	for id in ids:
		assert_eq(w.get_entity(id).order, "idle")
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			assert_true(Fx.dist(w.get_entity(ids[i]).pos, w.get_entity(ids[j]).pos) >= 500)
	durations.sort()
	var p95: int = durations[durations.size() * 95 / 100]
	assert_true(p95 < 30000, "p95 tick %d us" % p95)
	assert_true(worst < 60000, "worst tick %d us" % worst)


func test_gathering_still_works_with_queued_paths() -> void:
	var w := MatchSetup.create(21)
	var sched := Replay.sample_schedule(w)
	for t in 2400:
		w.step(sched.get(t, []))
	assert_true(w.stock[0].scrap > 150)  # replay spends 50 scrap on salvage_tools at tick 1200
