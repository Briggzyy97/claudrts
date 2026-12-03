extends TestCase


func test_destroying_last_building_wins() -> void:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	var h1 := w.spawn_building(1, "hub", Vector2i(30, 30))
	w.step([])
	assert_eq(w.winner, -1)
	w.damage(h1, 5000, -1)
	w.step([])
	assert_eq(w.winner, 0)
	assert_true(w.defeated[1])


func test_units_alone_do_not_prevent_defeat() -> void:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	w.spawn_unit(1, "militia", Vector2i(30, 30))
	w.step([])
	assert_eq(w.winner, 0)


func test_foundation_counts_as_building() -> void:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	w.spawn_building(1, "wall", Vector2i(30, 30), false)
	w.step([])
	assert_eq(w.winner, -1)


func test_draw_keeps_winner_unset_and_accepts_commands() -> void:
	var w := World.new(GameMap.new(40), 2)
	var h0 := w.spawn_building(0, "hub", Vector2i(1, 1))
	var h1 := w.spawn_building(1, "hub", Vector2i(30, 30))
	w.damage(h0, 5000, -1)
	w.damage(h1, 5000, -1)
	w.step([])
	assert_eq(w.winner, -1)
	assert_true(w.defeated[0] and w.defeated[1])
	w.step([])
	assert_eq(w.winner, -1)


func test_defeat_is_sticky_and_in_hash() -> void:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	var h1 := w.spawn_building(1, "hub", Vector2i(30, 30))
	w.step([])
	var before := w.state_hash()
	w.damage(h1, 5000, -1)
	w.step([])
	w.spawn_building(1, "wall", Vector2i(20, 20))
	w.step([])
	assert_eq(w.winner, 0)
	assert_true(w.defeated[1])
	assert_ne(before, w.state_hash())


func test_extended_replay_deterministic() -> void:
	var sched := Replay.sample_schedule(MatchSetup.create(21))
	assert_eq(Replay.run(21, sched, 3000), Replay.run(21, sched, 3000))


func test_extended_schedule_entries() -> void:
	var w := MatchSetup.create(21)
	var before := w.state_hash()
	var sched := Replay.sample_schedule(w)
	assert_eq(w.state_hash(), before)
	assert_eq(w.tick, 0)
	for t in [0, 100, 300, 600, 900, 1500]:
		assert_true(sched.has(t))
	assert_eq(sched[100][0]["type"], "build")
	assert_eq(sched[100][0]["building"], "shelter")
	assert_eq(sched[900][0]["type"], "train")
	assert_eq(sched[1500][0]["type"], "attack")


func test_first_step_reveal_precedes_commands() -> void:
	var w := World.new(GameMap.new(40), 2)
	var s := w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	w.spawn_building(0, "hub", Vector2i(2, 2))
	w.spawn_building(1, "hub", Vector2i(30, 30))
	assert_false(w.can_place(0, "shelter", Vector2i(14, 10)))
	w.step([Commands.build(0, [s.id], "shelter", Vector2i(14, 10))])
	var found := false
	for id in w.sorted_ids():
		var e: Entity = w.get_entity(id)
		if e.kind == "building" and e.type == "shelter":
			found = true
	assert_true(found)


func test_winner_is_sticky() -> void:
	var w := World.new(GameMap.new(40), 2)
	var h0 := w.spawn_building(0, "hub", Vector2i(1, 1))
	var h1 := w.spawn_building(1, "hub", Vector2i(30, 30))
	w.damage(h1, 5000, -1)
	w.step([])
	w.damage(h0, 5000, -1)
	w.step([])
	assert_eq(w.winner, 0)


func test_is_draw_only_when_every_player_defeated() -> void:
	var w := World.new(GameMap.new(40), 2)
	var h0 := w.spawn_building(0, "hub", Vector2i(1, 1))
	var h1 := w.spawn_building(1, "hub", Vector2i(30, 30))
	w.step([])
	assert_false(w.is_draw())
	assert_eq(EndOverlay.result_for(w, 0), "")
	w.damage(h0, 5000, -1)
	w.damage(h1, 5000, -1)
	w.step([])
	assert_true(w.is_draw())
	assert_eq(EndOverlay.result_for(w, 0), "Draw")


func test_win_is_not_a_draw() -> void:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	var h1 := w.spawn_building(1, "hub", Vector2i(30, 30))
	w.damage(h1, 5000, -1)
	w.step([])
	assert_false(w.is_draw())
	assert_eq(EndOverlay.result_for(w, 0), "Victory")
	assert_eq(EndOverlay.result_for(w, 1), "Defeat")
