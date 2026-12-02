extends TestCase


func _setup() -> Array:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	var u := w.spawn_unit(0, "scavenger", Vector2i(6, 2))
	return [w, u]


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


func _of_type(w: World, type: String) -> Entity:
	return w.entities.values().filter(func(e): return e.type == type)[0]


func test_build_shelter_completes_and_adds_pop() -> void:
	var a := _setup()
	var w: World = a[0]
	w.step([Commands.build(0, [a[1].id], "shelter", Vector2i(8, 2))])
	assert_eq(w.stock[0].scrap, 170)
	_run(w, 400)
	var s := _of_type(w, "shelter")
	assert_true(s.complete)
	assert_eq(s.hp, 400)
	assert_eq(Economy.pop_cap(w, 0), 10)
	assert_eq(a[1].order, "idle")


func test_two_builders_twice_as_fast() -> void:
	var a := _setup()
	var w: World = a[0]
	var u2 := w.spawn_unit(0, "scavenger", Vector2i(6, 3))
	w.step([Commands.build(0, [a[1].id, u2.id], "shelter", Vector2i(8, 2))])
	_run(w, 40)
	var s := _of_type(w, "shelter")
	var p := s.progress
	_run(w, 10)
	assert_eq(s.progress - p, 20)


func test_hp_grows_with_progress() -> void:
	var a := _setup()
	var w: World = a[0]
	w.step([Commands.build(0, [a[1].id], "shelter", Vector2i(8, 2))])
	var s := _of_type(w, "shelter")
	while s.progress < 150:
		w.step([])
	assert_eq(s.hp, 1 + 200)


func test_build_rejections_charge_nothing() -> void:
	var a := _setup()
	var w: World = a[0]
	var id: int = a[1].id
	w.spawn_unit(1, "militia", Vector2i(20, 20))
	w.map.set_terrain(Vector2i(30, 30), GameMap.WATER)
	for cmd in [
		Commands.build(0, [id], "shelter", Vector2i(19, 19)),
		Commands.build(0, [id], "shelter", Vector2i(30, 30)),
		Commands.build(0, [id], "barracks", Vector2i(39, 39)),
		Commands.build(0, [id], "hub", Vector2i(10, 10)),
		Commands.build(0, [id], "castle", Vector2i(10, 10)),
	]:
		w.step([cmd])
	assert_eq(w.stock[0], Defs.START_STOCK)
	assert_eq(w.entities.values().filter(func(e): return e.kind == "building").size(), 1)


func test_military_cannot_build() -> void:
	var a := _setup()
	var w: World = a[0]
	var m := w.spawn_unit(0, "militia", Vector2i(6, 4))
	w.step([Commands.build(0, [m.id], "shelter", Vector2i(8, 2))])
	assert_eq(w.stock[0].scrap, 200)


func test_assist_and_farm_builder_auto_gathers() -> void:
	var a := _setup()
	var w: World = a[0]
	var u2 := w.spawn_unit(0, "scavenger", Vector2i(6, 4))
	w.step([Commands.build(0, [a[1].id], "farm", Vector2i(8, 2))])
	var f := _of_type(w, "farm")
	w.step([Commands.assist(0, [u2.id], f.id)])
	_run(w, 300)
	assert_true(f.complete)
	assert_eq(f.amount <= 250, true)
	assert_eq(a[1].order, "gather")
	assert_eq(a[1].target_id, f.id)


func test_unreachable_foundation_builder_goes_idle() -> void:
	var a := _setup()
	var w: World = a[0]
	# wall the foundation's whole ring off from the builder
	for y in range(0, 6):
		for x in range(7, 11):
			if (x < 8 or x > 9 or y < 2 or y > 3) and w.map.is_passable(Vector2i(x, y)):
				w.map.set_blocked(Vector2i(x, y), true)
	w.step([Commands.build(0, [a[1].id], "shelter", Vector2i(8, 2))])
	_run(w, 5)
	assert_eq(a[1].order, "idle")
