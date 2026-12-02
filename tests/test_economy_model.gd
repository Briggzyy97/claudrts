extends TestCase


func _w() -> World:
	return World.new(GameMap.new(40), 2)


func test_scrap_drops_at_scrapyard_not_fuel_depot() -> void:
	var w := _w()
	w.spawn_building(0, "fuel_depot", Vector2i(10, 5))
	var yard := w.spawn_building(0, "scrapyard", Vector2i(20, 5))
	var s := w.spawn_resource("scrap_heap", Vector2i(14, 6))
	var u := w.spawn_unit(0, "scavenger", Vector2i(13, 6))
	w.step([Commands.gather(0, [u.id], s.id)])
	for i in 900:
		w.step([])
	assert_true(w.stock[0].scrap > 200)
	assert_true(w.is_dropoff_for(yard, "scrap"))
	assert_false(w.is_dropoff_for(w.get_entity(1), "scrap"))


func test_incomplete_building_is_not_dropoff() -> void:
	var w := _w()
	var y := w.spawn_building(0, "scrapyard", Vector2i(5, 5), false)
	assert_false(w.is_dropoff_for(y, "scrap"))
	assert_eq(y.hp, 1)
	assert_false(y.complete)


func test_farm_gatherable_only_by_owner_when_complete() -> void:
	var w := _w()
	var f := w.spawn_building(0, "farm", Vector2i(5, 5))
	f.amount = 250
	var mine := w.spawn_unit(0, "scavenger", Vector2i(4, 4))
	var theirs := w.spawn_unit(1, "scavenger", Vector2i(8, 8))
	assert_true(w.is_gatherable_by(f, mine))
	assert_false(w.is_gatherable_by(f, theirs))


func test_farm_depletes_and_is_removed() -> void:
	var w := _w()
	w.spawn_building(0, "hub", Vector2i(1, 1))
	var f := w.spawn_building(0, "farm", Vector2i(6, 1))
	f.amount = 3
	var u := w.spawn_unit(0, "scavenger", Vector2i(5, 1))
	w.step([Commands.gather(0, [u.id], f.id)])
	for i in 600:
		w.step([])
	assert_eq(w.get_entity(f.id), null)
	assert_eq(w.stock[0].food, 203)


func test_defs_defaults() -> void:
	assert_eq(Defs.stat(Defs.building_def("shelter"), "trains", []), [])
	assert_eq(Defs.stat(Defs.building_def("hub"), "pop", 0), 5)
