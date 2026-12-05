extends TestCase


func _w() -> World:
	return World.new(GameMap.new(40), 2)


func _en(w: World, owner: int = -1) -> Entity:
	return w.spawn_building(owner, "rail_clan", Vector2i(20, 20))


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


func _put(u: Entity, t: Vector2i) -> void:
	u.tile = t
	u.pos = Fx.tile_center(t)


func test_uncontested_capture_takes_400_ticks() -> void:
	var w := _w()
	var en := _en(w)
	w.spawn_unit(0, "militia", Vector2i(19, 20))
	_run(w, 399)
	assert_eq(en.owner, -1)
	assert_eq(en.capture_progress, 399)
	_run(w, 1)
	assert_eq(en.owner, 0)
	assert_eq(en.capture_progress, 0)
	assert_eq(en.capture_player, -1)


func test_no_progress_while_guards_alive() -> void:
	var w := _w()
	var en := _en(w)
	var g := w.spawn_unit(-1, "warden", Vector2i(24, 24))
	w.make_guard(g, en)
	w.spawn_unit(0, "scavenger", Vector2i(19, 20))
	_run(w, 500)
	assert_eq(en.capture_progress, 0)
	assert_eq(en.owner, -1)


func test_two_players_present_pause() -> void:
	var w := _w()
	var en := _en(w)
	var a := w.spawn_unit(0, "militia", Vector2i(19, 20))
	_run(w, 100)
	assert_eq(en.capture_progress, 100)
	w.spawn_unit(1, "militia", Vector2i(24, 20))
	_run(w, 200)
	assert_eq(en.capture_progress, 100)
	assert_eq(en.capture_player, 0)
	assert_eq(a.owner, 0)


func test_leaving_decays_progress() -> void:
	var w := _w()
	var en := _en(w)
	var u := w.spawn_unit(0, "militia", Vector2i(19, 20))
	_run(w, 200)
	assert_eq(en.capture_progress, 200)
	_put(u, Vector2i(5, 5))
	_run(w, 100)
	assert_eq(en.capture_progress, 100)
	assert_eq(en.capture_player, 0)
	_run(w, 100)
	assert_eq(en.capture_progress, 0)
	assert_eq(en.capture_player, -1)


func test_other_player_reverses_then_switches() -> void:
	var w := _w()
	var en := _en(w)
	var a := w.spawn_unit(0, "militia", Vector2i(19, 20))
	_run(w, 100)
	_put(a, Vector2i(5, 5))
	w.spawn_unit(1, "militia", Vector2i(24, 20))
	_run(w, 49)
	assert_eq(en.capture_progress, 2)
	assert_eq(en.capture_player, 0)
	_run(w, 1)
	assert_eq(en.capture_progress, 0)
	assert_eq(en.capture_player, -1)
	_run(w, 1)
	assert_eq(en.capture_player, 1)
	assert_eq(en.capture_progress, 1)
	_run(w, 9)
	assert_eq(en.capture_progress, 10)


func test_owner_presence_defends() -> void:
	var w := _w()
	var en := _en(w, 0)
	w.spawn_unit(0, "militia", Vector2i(19, 20))
	w.spawn_unit(1, "militia", Vector2i(24, 20))
	_run(w, 500)
	assert_eq(en.owner, 0)
	assert_eq(en.capture_progress, 0)
	assert_eq(en.capture_player, -1)


func test_recapture_clears_queue_without_refund() -> void:
	var w := _w()
	var en := _en(w, 0)
	en.queue.append("trait_rail_clan")
	en.train_timer = 50
	en.rally = Vector2i(3, 3)
	w.stock[0]["scrap"] -= 200
	var scrap: int = w.stock[0]["scrap"]
	w.spawn_unit(1, "militia", Vector2i(19, 20))
	_run(w, 400)
	assert_eq(en.owner, 1)
	assert_eq(en.queue.size(), 0)
	assert_eq(en.train_timer, 0)
	assert_eq(en.rally, Vector2i(-1, -1))
	assert_eq(w.stock[0]["scrap"], scrap)


func test_guard_respawn_only_while_neutral() -> void:
	var w := _w()
	var en := _en(w)
	var guards := func() -> Array:
		return w.entities.values().filter(func(e): return e.kind == "unit" and e.home_id == en.id)
	_run(w, 1199)
	assert_eq(guards.call().size(), 0)
	_run(w, 1)
	assert_eq(guards.call().size(), 1)
	assert_eq(guards.call()[0].type, "warden")
	assert_eq(guards.call()[0].home_id, en.id)
	_run(w, 1200)
	assert_eq(guards.call()[1].type, "sentinel")
	_run(w, 1200 * 6)
	assert_eq(guards.call().size(), Defs.GUARD_MAX)
	var w2 := _w()
	var owned := _en(w2, 0)
	_run(w2, 2500)
	assert_eq(owned.guard_timer, 0)
	assert_eq(w2.entities.values().filter(func(e): return e.kind == "unit").size(), 0)


func test_presence_counts_at_the_diagonal_corner_of_the_capture_square() -> void:
	var w := _w()
	var en := _en(w)
	w.spawn_unit(0, "militia", Vector2i(17, 17))  # 3 tiles diagonally from the footprint corner
	_run(w, 5)
	assert_eq(en.capture_progress, 5)
	var far := _w()
	var en2 := _en(far)
	far.spawn_unit(0, "militia", Vector2i(16, 16))  # 4 tiles: outside
	_run(far, 5)
	assert_eq(en2.capture_progress, 0)
