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


func _wall_ring(w: World, top_left: Vector2i, f: int) -> void:
	for y in range(top_left.y - 1, top_left.y + f + 1):
		for x in range(top_left.x - 1, top_left.x + f + 1):
			var inside := x >= top_left.x and x < top_left.x + f and y >= top_left.y and y < top_left.y + f
			if not inside:
				w.map.set_blocked(Vector2i(x, y), true)


func test_walled_in_resource_stays_idle() -> void:
	var a := _setup()
	var w: World = a[0]
	_wall_ring(w, Vector2i(14, 6), 1)
	w.step([Commands.gather(0, [a[1].id], a[3].id)])
	_run(w, 100)
	assert_eq(a[1].order, "idle")
	assert_eq(a[3].amount, 300)
	assert_eq(w.stock[0].scrap, 200)
	assert_eq(a[1].carry, 0)


func test_walled_in_hub_no_deposit() -> void:
	var a := _setup()
	var w: World = a[0]
	_wall_ring(w, Vector2i(5, 5), 3)
	w.step([Commands.gather(0, [a[1].id], a[3].id)])
	_run(w, 800)
	assert_eq(a[1].order, "idle")
	assert_eq(a[1].carry, 10)
	assert_eq(w.stock[0].scrap, 200)


func test_two_walled_in_resources_go_idle_without_wandering() -> void:
	# Both scrap heaps are sealed off; the unit must not shuttle between them.
	var a := _setup()
	var w: World = a[0]
	var s2 := w.spawn_resource("scrap_heap", Vector2i(14, 12))
	_wall_ring(w, Vector2i(14, 6), 1)
	_wall_ring(w, Vector2i(14, 12), 1)
	w.step([Commands.gather(0, [a[1].id], a[3].id)])
	assert_eq(a[1].order, "idle")
	assert_eq(a[1].path.size(), 0)
	_run(w, 400)
	assert_eq(a[1].order, "idle")
	assert_eq(Fx.to_tile(a[1].pos), Vector2i(9, 6))
	assert_eq(s2.amount, 300)


func test_walker_retargets_on_the_tick_its_node_vanishes() -> void:
	var w := World.new(GameMap.new(40), 1)
	w.spawn_building(0, "hub", Vector2i(5, 5))
	var harvester := w.spawn_unit(0, "scavenger", Vector2i(13, 6))  # lower id: updates first
	var walker := w.spawn_unit(0, "scavenger", Vector2i(30, 20))
	var a := w.spawn_resource("scrap_heap", Vector2i(14, 6))
	var b := w.spawn_resource("scrap_heap", Vector2i(27, 14))
	a.amount = 1
	w.step([Commands.gather(0, [harvester.id, walker.id], a.id)])
	while w.get_entity(a.id) != null and w.tick < 200:
		assert_eq(walker.target_id, a.id)
		w.step([])
	assert_eq(w.get_entity(a.id), null)
	assert_true(Fx.dist(walker.pos, Fx.tile_center(Vector2i(14, 6))) > 3000, "walker still far from A")
	assert_eq(walker.target_id, b.id)
	assert_eq(walker.gather_state, "to_resource")


func test_switching_resource_type_clears_carry_res() -> void:
	var a := _setup()
	var w: World = a[0]
	var u: Entity = a[1]
	var food := w.spawn_resource("food_crop", Vector2i(9, 12))
	u.carry = 5
	u.carry_res = "scrap"
	w.step([Commands.gather(0, [u.id], food.id)])
	assert_eq(u.carry, 0)
	assert_eq(u.carry_res, "")
