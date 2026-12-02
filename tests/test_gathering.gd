extends TestCase


func _setup() -> Array:  # [world, unit, hub, scrap]
	var w := World.new(GameMap.new(40), 1)
	var hub := w.spawn_building(0, "hub", Vector2i(5, 5))
	var u := w.spawn_unit(0, "scavenger", Vector2i(9, 6))
	var s := w.spawn_resource("scrap_heap", Vector2i(14, 6))
	return [w, u, hub, s]


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


func test_gather_cycle_deposits_to_stock() -> void:
	var a := _setup()
	var w: World = a[0]
	w.step([Commands.gather(0, [a[1].id], a[3].id)])
	_run(w, 1200)
	assert_true(w.stock[0].scrap >= 200 + 10, "deposited at least one load")
	assert_eq(a[3].amount + (w.stock[0].scrap - 200) + a[1].carry, 300)


func test_harvest_rate() -> void:
	var a := _setup()
	var w: World = a[0]
	var u: Entity = a[1]
	w.step([Commands.gather(0, [u.id], a[3].id)])
	while u.gather_state != "harvesting":
		w.step([])
	_run(w, 80)
	assert_eq(u.carry, 2)


func test_gather_non_resource_ignored() -> void:
	var a := _setup()
	var w: World = a[0]
	w.step([Commands.gather(0, [a[1].id], a[2].id)])
	assert_eq(a[1].order, "idle")


func test_gather_non_int_target_ignored() -> void:
	var a := _setup()
	var w: World = a[0]
	w.step([{"type": "gather", "player": 0, "units": [a[1].id], "target": "x"}])
	assert_eq(a[1].order, "idle")


func test_depleted_node_retargets() -> void:
	var a := _setup()
	var w: World = a[0]
	var s2 := w.spawn_resource("scrap_heap", Vector2i(16, 9))
	a[3].amount = 3
	w.step([Commands.gather(0, [a[1].id], a[3].id)])
	_run(w, 600)
	assert_eq(w.get_entity(a[3].id), null)
	assert_eq(a[1].target_id, s2.id)
	assert_eq(a[1].order, "gather")


func test_depleted_no_alternative_goes_idle() -> void:
	var a := _setup()
	var w: World = a[0]
	a[3].amount = 3
	w.step([Commands.gather(0, [a[1].id], a[3].id)])
	_run(w, 800)
	assert_eq(a[1].order, "idle")
	assert_eq(w.stock[0].scrap, 203)


func test_move_cancels_gather_keeps_carry() -> void:
	var a := _setup()
	var w: World = a[0]
	var u: Entity = a[1]
	w.step([Commands.gather(0, [u.id], a[3].id)])
	_run(w, 300)
	var c := u.carry
	w.step([Commands.move(0, [u.id], Vector2i(30, 30))])
	assert_eq(u.order, "move")
	assert_eq(u.carry, c)


func test_no_dropoff_goes_idle_keeping_carry() -> void:
	var a := _setup()
	var w: World = a[0]
	var u: Entity = a[1]
	w.remove_entity(a[2].id)
	w.step([Commands.gather(0, [u.id], a[3].id)])
	_run(w, 800)
	assert_eq(u.order, "idle")
	assert_eq(u.carry, 10)
	assert_eq(w.stock[0].scrap, 200)
