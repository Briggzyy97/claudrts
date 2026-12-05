extends TestCase

const NONE := Vector2i(-1, -1)


func _w() -> World:
	return World.new(GameMap.new(60), 2)


func _squad(w: World) -> Array:
	var out: Array = []
	for i in 4:
		out.append(w.spawn_unit(0, "militia", Vector2i(10, 28 + i)))
	return out


func _ids(units: Array) -> Array:
	return units.map(func(u): return u.id)


func test_group_kills_enemies_en_route_then_arrives() -> void:
	var w := _w()
	var squad := _squad(w)
	var s1 := w.spawn_unit(1, "scavenger", Vector2i(22, 30))
	var s2 := w.spawn_unit(1, "scavenger", Vector2i(30, 31))
	w.step([Commands.attack_move(0, _ids(squad), Vector2i(40, 30))])
	for u in squad:
		assert_true(u.amove_goal != NONE)
	var attacked := false
	for i in 1500:
		w.step([])
		for u in squad:
			if u.order == "attack":
				attacked = true
	assert_true(attacked)
	assert_true(w.get_entity(s1.id) == null)
	assert_true(w.get_entity(s2.id) == null)
	for u in squad:
		assert_eq(u.order, "idle")
		assert_eq(u.amove_goal, NONE)
		assert_true(Fx.dist(u.pos, Fx.tile_center(Vector2i(40, 30))) < 6000, "reached the goal area")


func test_scavenger_in_order_just_moves() -> void:
	var w := _w()
	var s := w.spawn_unit(0, "scavenger", Vector2i(10, 30))
	var e := w.spawn_unit(1, "scavenger", Vector2i(14, 30))
	w.step([Commands.attack_move(0, [s.id], Vector2i(30, 30))])
	assert_eq(s.amove_goal, NONE)
	for i in 1000:
		w.step([])
		assert_ne(s.order, "attack")
	assert_eq(e.hp, 25)
	assert_eq(s.order, "idle", "pos %s path %d" % [s.pos, s.path.size()])


func test_move_cancels_attack_move() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 30))
	var e := w.spawn_unit(1, "scavenger", Vector2i(14, 30))
	w.step([Commands.attack_move(0, [m.id], Vector2i(30, 30))])
	w.step([Commands.move(0, [m.id], Vector2i(10, 40))])
	assert_eq(m.amove_goal, NONE)
	for i in 50:
		w.step([])
		assert_ne(m.order, "attack")
	assert_eq(e.hp, 25)


func test_stop_clears_attack_move() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 30))
	w.step([Commands.attack_move(0, [m.id], Vector2i(30, 30))])
	w.step([Commands.stop(0, [m.id])])
	assert_eq(m.amove_goal, NONE)
	assert_eq(m.order, "idle")


func test_leash_gives_up_and_resumes() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 30))
	var e := w.spawn_unit(1, "scavenger", Vector2i(15, 30))
	w.step([Commands.attack_move(0, [m.id], Vector2i(40, 30))])
	var engaged := false
	for i in 20:
		w.step([])
		if m.order == "attack":
			engaged = true
			break
	assert_true(engaged)
	assert_true(m.auto_target)
	# the target bolts far beyond sight * 1.5 (9000 milli)
	e.pos = Fx.tile_center(Vector2i(10, 55))
	e.tile = Vector2i(10, 55)
	w.step([])
	assert_eq(m.order, "move")
	assert_eq(m.amove_goal, Vector2i(40, 30))
	assert_eq(m.path_goal, Vector2i(40, 30))


func test_malformed_tile_ignored() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 30))
	w.step([{"type": "attack_move", "player": 0, "units": [m.id], "tile": "x"}])
	w.step([{"type": "attack_move", "player": 0, "units": "bad", "tile": Vector2i(5, 5)}])
	assert_eq(m.order, "idle")
	assert_eq(m.amove_goal, NONE)


func test_goal_clamped_and_other_players_units_ignored() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 30))
	var o := w.spawn_unit(1, "militia", Vector2i(12, 30))
	w.step([Commands.attack_move(0, [m.id, o.id], Vector2i(500, 30))])
	assert_eq(m.amove_goal, Vector2i(59, 30))
	assert_eq(o.amove_goal, NONE)


func test_hash_unchanged_when_unset_and_differs_when_set() -> void:
	var a := _w()
	var m := a.spawn_unit(0, "militia", Vector2i(10, 30))
	var h := a.state_hash()
	m.amove_goal = Vector2i(5, 5)
	assert_ne(a.state_hash(), h)
	m.amove_goal = NONE
	assert_eq(a.state_hash(), h)


func test_t_mode_logic_builds_attack_move() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 30))
	var enemy := w.spawn_unit(1, "militia", Vector2i(12, 30))
	var cmds := OrderLogic.attack_move_commands(w, 0, [m.id, enemy.id], Vector2i(20, 21))
	assert_eq(cmds.size(), 1)
	assert_eq(cmds[0], Commands.attack_move(0, [m.id], Vector2i(20, 21)))
	assert_eq(OrderLogic.attack_move_commands(w, 0, [], Vector2i(1, 1)), [])
	assert_eq(OrderLogic.attack_move_commands(w, 0, [enemy.id], Vector2i(1, 1)), [])


func test_moving_attack_mover_retaliates_against_last_attacker() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 30))
	var e := w.spawn_unit(1, "scavenger", Vector2i(18, 30))  # 8 tiles: outside sight 6, inside leash 9
	w.step([Commands.attack_move(0, [m.id], Vector2i(40, 30))])
	assert_eq(m.order, "move")
	m.last_attacker = e.id
	w.step([])
	assert_eq(m.order, "attack")
	assert_eq(m.target_id, e.id)
	assert_true(m.auto_target)
	assert_eq(m.amove_goal, Vector2i(40, 30))
	# an attacker beyond the leash is ignored
	var m2 := w.spawn_unit(0, "militia", Vector2i(10, 40))
	var far := w.spawn_unit(1, "scavenger", Vector2i(10, 55))
	w.step([Commands.attack_move(0, [m2.id], Vector2i(40, 40))])
	m2.last_attacker = far.id
	w.step([])
	assert_eq(m2.order, "move")
