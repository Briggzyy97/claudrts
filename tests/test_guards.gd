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
	var home := w.spawn_building(-1, "wall", Vector2i(30, 30))  # stand-in home until Task 2
	var g := _guard(w, "warden", Vector2i(31, 32), home)
	var m := w.spawn_unit(0, "militia", Vector2i(32, 32))
	w.step([Commands.attack(0, [m.id], g.id)])
	assert_eq(g.hp, 60 - 5)
	_run(w, 3)
	assert_true(m.hp < 45)


func test_guards_ignore_units_outside_radius_and_never_fight_guards() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "wall", Vector2i(30, 30))
	var g := _guard(w, "warden", Vector2i(31, 32), home)
	var g2 := _guard(w, "warden", Vector2i(32, 32), home)
	var far := w.spawn_unit(0, "scavenger", Vector2i(30, 41))
	_run(w, 20)
	assert_eq(g.order, "idle")
	assert_eq(far.hp, 25)
	assert_eq(g2.hp, 60)


func test_guard_leash_returns_home() -> void:
	var w := _w()
	var home := w.spawn_building(-1, "wall", Vector2i(30, 30))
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
	var home := w.spawn_building(-1, "wall", Vector2i(30, 30))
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
