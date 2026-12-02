extends TestCase


func _w() -> World:
	return World.new(GameMap.new(40), 2)


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


func test_dist_to_building_rect() -> void:
	var w := _w()
	var b := w.spawn_building(1, "barracks", Vector2i(10, 10))
	var u := w.spawn_unit(0, "militia", Vector2i(8, 11))
	assert_eq(Combat.dist_to(u, b), 1500)


func test_militia_kills_scavenger() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(5, 5))
	var s := w.spawn_unit(1, "scavenger", Vector2i(6, 5))
	w.step([Commands.attack(0, [m.id], s.id)])
	_run(w, 200)
	assert_eq(w.get_entity(s.id), null)
	assert_eq(m.order, "idle")


func test_damage_formula_and_cooldown() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(5, 5))
	var t := w.spawn_unit(1, "militia", Vector2i(6, 5))
	w.step([Commands.attack(0, [m.id], t.id)])
	assert_eq(t.hp, 45 - 5)
	_run(w, 39)
	assert_eq(t.hp, 40)
	_run(w, 1)
	assert_eq(t.hp, 35)
	assert_eq(t.last_attacker, m.id)


func test_crossbow_attacks_from_range_without_moving() -> void:
	var w := _w()
	var c := w.spawn_unit(0, "crossbow", Vector2i(5, 5))
	var t := w.spawn_unit(1, "scavenger", Vector2i(9, 5))
	w.step([Commands.attack(0, [c.id], t.id)])
	assert_eq(t.hp, 20)
	assert_eq(c.tile, Vector2i(5, 5))


func test_chases_out_of_range_target() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(2, 2))
	var t := w.spawn_unit(1, "scavenger", Vector2i(12, 2))
	w.step([Commands.attack(0, [m.id], t.id)])
	_run(w, 400)
	assert_eq(w.get_entity(t.id), null)


func test_target_killed_by_other_attacker_same_tick() -> void:
	var w := _w()
	var a := w.spawn_unit(0, "militia", Vector2i(5, 5))
	var b := w.spawn_unit(0, "militia", Vector2i(5, 6))
	var t := w.spawn_unit(1, "scavenger", Vector2i(6, 5))
	t.hp = 5
	w.step([Commands.attack(0, [a.id, b.id], t.id)])
	assert_eq(w.get_entity(t.id), null)
	_run(w, 5)
	assert_eq(b.order, "idle")
	w.step([Commands.attack(0, [a.id], t.id)])
	assert_eq(a.order, "idle")


func test_cannot_attack_own_or_neutral() -> void:
	var w := _w()
	var m := w.spawn_unit(0, "militia", Vector2i(5, 5))
	var own := w.spawn_unit(0, "scavenger", Vector2i(6, 5))
	var r := w.spawn_resource("scrap_heap", Vector2i(7, 5))
	w.step([Commands.attack(0, [m.id], own.id), Commands.attack(0, [m.id], r.id)])
	assert_eq(m.order, "idle")


func test_destroying_building_unblocks() -> void:
	var w := _w()
	var wall := w.spawn_building(1, "wall", Vector2i(6, 5))
	wall.hp = 4
	var m := w.spawn_unit(0, "militia", Vector2i(5, 5))
	w.step([Commands.attack(0, [m.id], wall.id)])
	assert_eq(w.get_entity(wall.id), null)
	assert_true(w.map.is_passable(Vector2i(6, 5)))


func test_foundation_destroyed_builders_idle() -> void:
	var w := _w()
	w.spawn_building(0, "hub", Vector2i(1, 1))
	var u := w.spawn_unit(0, "scavenger", Vector2i(6, 2))
	w.step([Commands.build(0, [u.id], "shelter", Vector2i(8, 2))])
	_run(w, 30)
	var s: Entity = w.entities.values().filter(func(e): return e.type == "shelter")[0]
	var m := w.spawn_unit(1, "militia", Vector2i(10, 3))
	s.hp = 2
	w.step([Commands.attack(1, [m.id], s.id)])
	w.step([])
	assert_eq(w.get_entity(s.id), null)
	assert_eq(u.order, "idle")
	assert_true(w.map.is_passable(Vector2i(8, 2)))
	assert_eq(w.stock[0].scrap, 170)
