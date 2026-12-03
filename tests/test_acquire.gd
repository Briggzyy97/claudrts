extends TestCase


func _w() -> World:
	return World.new(GameMap.new(60), 2)


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


func test_grid_query_ascending_and_radius() -> void:
	var w := _w()
	var a := w.spawn_unit(0, "militia", Vector2i(10, 10))
	var b := w.spawn_unit(0, "militia", Vector2i(13, 10))
	w.spawn_unit(0, "militia", Vector2i(30, 30))
	w.grid.rebuild(w)
	assert_eq(w.grid.query(Fx.tile_center(Vector2i(10, 10)), 3000), [a.id, b.id])


func test_grid_query_building_half_footprint() -> void:
	var w := _w()
	var b := w.spawn_building(1, "barracks", Vector2i(20, 20))  # centre (21500, 21500)
	w.grid.rebuild(w)
	# centre is 2500 from (19000, 21500); radius 1000 + half footprint 1500 reaches it
	assert_eq(w.grid.query(Vector2i(19000, 21500), 1000), [b.id])
	assert_eq(w.grid.query(Vector2i(19000, 21500), 900), [])


func test_idle_militia_acquires_enemy_in_sight() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 10))
	var e := w.spawn_unit(1, "scavenger", Vector2i(15, 10))
	_run(w, 10)
	assert_eq(m.order, "attack")
	assert_eq(m.target_id, e.id)


func test_scavengers_do_not_acquire() -> void:
	var w := _w()
	var s := w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	w.spawn_unit(1, "scavenger", Vector2i(12, 10))
	_run(w, 20)
	assert_eq(s.order, "idle")


func test_out_of_sight_not_acquired() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 10))
	w.spawn_unit(1, "scavenger", Vector2i(20, 10))
	_run(w, 20)
	assert_eq(m.order, "idle")


func test_units_preferred_over_buildings() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 10))
	w.spawn_building(1, "shelter", Vector2i(12, 10))
	var e := w.spawn_unit(1, "scavenger", Vector2i(15, 10))
	_run(w, 5)
	assert_eq(m.target_id, e.id)


func test_building_acquired_when_no_unit_but_not_walls() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 10))
	w.spawn_building(1, "wall", Vector2i(12, 10))
	_run(w, 10)
	assert_eq(m.order, "idle")
	var s := w.spawn_building(1, "shelter", Vector2i(10, 14))
	_run(w, 5)
	assert_eq(m.target_id, s.id)


func test_retaliation_when_attacked() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 10))
	var c := w.spawn_unit(1, "crossbow", Vector2i(10, 14))
	w.step([Commands.attack(1, [c.id], m.id)])
	# tick 1: (m.id + tick) % 5 != 0, so no staggered acquisition can fire; only retaliation
	assert_true((m.id + w.tick) % 5 != 0)
	assert_eq(m.order, "idle")
	w.step([])
	assert_eq(m.order, "attack")
	assert_eq(m.target_id, c.id)


func test_dead_last_attacker_ignored() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 10))
	m.last_attacker = 999
	_run(w, 6)
	assert_eq(m.order, "idle")
	assert_eq(m.last_attacker, -1)


func test_tower_keeps_in_range_target() -> void:
	var w := _w()
	var t := w.spawn_building(0, "watchtower", Vector2i(10, 10))
	var a := w.spawn_unit(1, "scavenger", Vector2i(15, 10))
	_run(w, 5)
	assert_eq(t.target_id, a.id)
	var b := w.spawn_unit(1, "scavenger", Vector2i(12, 10))  # nearer, but must not steal the target
	_run(w, 10)
	assert_eq(t.target_id, a.id)
	assert_eq(b.hp, 25)


func test_watchtower_shoots_units_in_range_only() -> void:
	var w := _w()
	w.spawn_building(0, "watchtower", Vector2i(10, 10))
	var near := w.spawn_unit(1, "scavenger", Vector2i(15, 10))
	var far := w.spawn_unit(1, "scavenger", Vector2i(25, 10))
	_run(w, 10)
	assert_true(near.hp < 25)
	assert_eq(far.hp, 25)


func test_foundation_tower_does_not_shoot() -> void:
	var w := _w()
	w.spawn_building(0, "watchtower", Vector2i(10, 10), false)
	var near := w.spawn_unit(1, "scavenger", Vector2i(15, 10))
	_run(w, 10)
	assert_eq(near.hp, 25)


func test_chase_gives_up_beyond_leash() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 10))
	var e := w.spawn_unit(1, "scavenger", Vector2i(14, 10))
	_run(w, 6)
	e.pos = Fx.tile_center(Vector2i(40, 10))
	e.tile = Vector2i(40, 10)
	_run(w, 15)
	assert_eq(m.order, "idle")


func test_unreachable_target_goes_idle_without_replanning() -> void:
	var w := _w()
	for y in 60:
		for x in range(14, 17):
			w.map.set_terrain(Vector2i(x, y), GameMap.WATER)
	var m := w.spawn_unit(0, "militia", Vector2i(10, 10))
	var e := w.spawn_unit(1, "scavenger", Vector2i(18, 10))
	w.step([Commands.attack(0, [m.id], e.id)])
	_run(w, 60)
	assert_eq(m.order, "idle")
	assert_eq(m.path_pending, false)


## The leash (sight * 1500) applies to auto-acquired targets only: a player's attack order
## keeps chasing however far the target gets.
func test_player_commanded_attack_is_not_leashed() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(10, 10))
	var e := w.spawn_unit(1, "scavenger", Vector2i(14, 10))
	w.step([Commands.attack(0, [m.id], e.id)])
	_run(w, 5)
	e.pos = Fx.tile_center(Vector2i(50, 10))
	e.tile = Vector2i(50, 10)
	_run(w, 100)
	assert_eq(m.order, "attack")
	assert_eq(m.target_id, e.id)
	assert_true(m.tile.x > 14, "chaser at %s" % m.tile)
	assert_true(Combat.dist_to(m, e) > int(Defs.UNITS["militia"]["sight"]) * 1500)


func test_player_commanded_attack_on_far_building_is_not_leashed() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(2, 2))
	var b := w.spawn_building(1, "barracks", Vector2i(50, 50))
	w.step([Commands.attack(0, [m.id], b.id)])
	_run(w, 100)
	assert_eq(m.order, "attack")
	assert_true(Combat.dist_to(m, b) > int(Defs.UNITS["militia"]["sight"]) * 1500)
	_run(w, 1400)
	assert_true(b.hp < 1200, "barracks hp %d" % b.hp)
