extends TestCase


func _w() -> World:
	return World.new(GameMap.new(60), 2)


func _guard(w: World, type: String, tile: Vector2i, home: Entity) -> Entity:
	var g := w.spawn_unit(-1, type, tile)
	w.make_guard(g, home)
	return g


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


func test_player_can_attack_guard_and_guard_fights_back() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "rail_clan", Vector2i(29, 29))
	var g := _guard(w, "warden", Vector2i(31, 32), home)
	var m := w.spawn_unit(0, "militia", Vector2i(32, 32))
	w.step([Commands.attack(0, [m.id], g.id)])
	assert_eq(g.hp, 60 - 5)
	_run(w, 3)
	assert_true(m.hp < 45)


func test_guards_ignore_units_outside_radius_and_never_fight_guards() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "rail_clan", Vector2i(29, 29))
	var g := _guard(w, "warden", Vector2i(31, 32), home)
	var g2 := _guard(w, "warden", Vector2i(32, 32), home)
	var far := w.spawn_unit(0, "scavenger", Vector2i(30, 41))
	_run(w, 20)
	assert_eq(g.order, "idle")
	assert_eq(far.hp, 25)
	assert_eq(g2.hp, 60)


func test_guard_leash_returns_home() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "rail_clan", Vector2i(29, 29))
	var g := _guard(w, "warden", Vector2i(31, 32), home)
	var bait := w.spawn_unit(0, "scavenger", Vector2i(34, 32))
	_run(w, 10)
	assert_eq(g.order, "attack")
	bait.pos = Fx.tile_center(Vector2i(50, 32))
	bait.tile = Vector2i(50, 32)
	_run(w, 200)
	assert_true(Fx.dist(g.pos, Fx.tile_center(Vector2i(31, 32))) <= 1500)
	assert_eq(g.order, "idle")


func test_guards_not_attackable_by_guards_and_resources_never_targets() -> void:
	var w := _w()
	var r := w.spawn_resource("scrap_heap", Vector2i(5, 5))
	var m := w.spawn_unit(0, "militia", Vector2i(6, 5))
	w.step([Commands.attack(0, [m.id], r.id)])
	assert_eq(m.order, "idle")


func test_guard_does_not_retaliate_outside_radius_and_never_targets_buildings() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "rail_clan", Vector2i(29, 29))
	var g := _guard(w, "warden", Vector2i(31, 32), home)
	var b := w.spawn_building(0, "shelter", Vector2i(33, 31))
	_run(w, 20)
	assert_eq(b.hp, b.max_hp)
	assert_eq(g.order, "idle")
	var far := w.spawn_unit(0, "crossbow", Vector2i(30, 40))
	w.damage(g, 1, far.id)
	_run(w, 3)
	assert_eq(g.order, "idle")


func test_valid_target_rules() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(5, 5))
	var m1 := w.spawn_unit(1, "militia", Vector2i(6, 5))
	var n1 := w.spawn_unit(-1, "warden", Vector2i(7, 5))
	var n2 := w.spawn_unit(-1, "warden", Vector2i(8, 5))
	var r := w.spawn_resource("scrap_heap", Vector2i(9, 5))
	assert_true(Combat.valid_target(m, m1))
	assert_true(Combat.valid_target(m, n1))
	assert_true(Combat.valid_target(n1, m))
	assert_false(Combat.valid_target(n1, n2))
	assert_false(Combat.valid_target(m, m))
	assert_false(Combat.valid_target(m, r))
	assert_false(Combat.valid_target(m, null))


func test_guard_answers_ranged_attacker_beyond_radius_within_leash() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "rail_clan", Vector2i(29, 29))
	var g := _guard(w, "warden", Vector2i(31, 34), home)
	var c := w.spawn_unit(0, "crossbow", Vector2i(30, 38))
	c.pos = Vector2i(30500, 38000)  # 7.5 tiles from the enclave centre (30.5, 30.5)
	w.step([Commands.attack(0, [c.id], g.id)])
	_run(w, 80)
	assert_eq(g.order, "attack")
	assert_eq(g.target_id, c.id)
	assert_true(c.hp < 30)


func test_returning_guard_hit_within_leash_re_engages() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "rail_clan", Vector2i(29, 29))
	var g := _guard(w, "warden", Vector2i(31, 32), home)
	g.pos = Fx.tile_center(Vector2i(31, 36))
	g.tile = Vector2i(31, 36)
	g.order = "move"
	Movement.plan_path(w, g, g.home_tile)
	var m := w.spawn_unit(0, "militia", Vector2i(32, 36))
	w.step([])
	w.damage(g, 1, m.id)
	w.step([])
	assert_eq(g.order, "attack")
	assert_eq(g.target_id, m.id)


func test_tower_never_damages_guard() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "rail_clan", Vector2i(29, 29))
	var g := _guard(w, "warden", Vector2i(31, 32), home)
	w.spawn_building(0, "watchtower", Vector2i(36, 32))
	_run(w, 100)
	assert_eq(g.hp, 60)


func test_idle_guard_regenerates_one_hp_per_20_ticks_up_to_max() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "rail_clan", Vector2i(29, 29))
	var g := _guard(w, "warden", Vector2i(31, 32), home)
	g.hp = 50
	_run(w, 60)
	assert_eq(g.hp, 53)
	_run(w, 400)
	assert_eq(g.hp, 60)


func test_guard_with_blocked_home_tile_does_not_thrash() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "rail_clan", Vector2i(29, 29))
	var g := _guard(w, "warden", Vector2i(31, 32), home)
	w.spawn_building(0, "wall", Vector2i(31, 32))
	var changes := 0
	var last := g.order
	for i in 400:
		w.step([])
		if g.order != last:
			changes += 1
			last = g.order
	assert_true(changes <= 2, "order changes: %d" % changes)


func test_commands_from_invalid_players_are_ignored() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "rail_clan", Vector2i(29, 29))
	var g := _guard(w, "warden", Vector2i(31, 32), home)
	for p in [-1, 2]:
		w.step([Commands.move(p, [g.id], Vector2i(5, 5)), Commands.stop(p, [g.id]),
				Commands.research(p, home.id, "trait_rail_clan")])
	assert_eq(g.order, "idle")
	assert_eq(g.path_goal, Vector2i(-1, -1))
	assert_true(home.queue.is_empty())
