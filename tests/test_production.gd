extends TestCase


func _setup() -> Array:
	var w := World.new(GameMap.new(40), 2)
	var hub := w.spawn_building(0, "hub", Vector2i(5, 5))
	return [w, hub]


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


func _units(w: World, type: String) -> Array:
	return w.entities.values().filter(func(e): return e.type == type)


func test_train_scavenger_takes_300_ticks() -> void:
	var a := _setup()
	var w: World = a[0]
	w.step([Commands.train(0, a[1].id, "scavenger")])
	assert_eq(w.stock[0].food, 150)
	_run(w, 298)
	assert_eq(_units(w, "scavenger").size(), 0)
	_run(w, 2)
	assert_eq(_units(w, "scavenger").size(), 1)


func test_queue_max_and_cancel_refunds() -> void:
	var a := _setup()
	var w: World = a[0]
	w.stock[0].food = 1000
	for i in 7:
		w.step([Commands.train(0, a[1].id, "scavenger")])
	assert_eq(a[1].queue.size(), 5)
	assert_eq(w.stock[0].food, 750)
	w.step([Commands.cancel(0, a[1].id)])
	assert_eq(a[1].queue.size(), 4)
	assert_eq(w.stock[0].food, 800)


func test_wrong_building_or_owner_rejected() -> void:
	var a := _setup()
	var w: World = a[0]
	var enemy := w.spawn_building(1, "hub", Vector2i(30, 30))
	w.step([Commands.train(0, a[1].id, "militia"), Commands.train(0, enemy.id, "scavenger")])
	assert_eq(a[1].queue.size(), 0)
	assert_eq(enemy.queue.size(), 0)
	assert_eq(w.stock[0].food, 200)


func test_pop_cap_pauses_then_resumes() -> void:
	var a := _setup()
	var w: World = a[0]
	w.stock[0].food = 1000
	for i in 5:
		w.spawn_unit(0, "scavenger", Vector2i(1, i))
	w.step([Commands.train(0, a[1].id, "scavenger")])
	_run(w, 400)
	assert_eq(_units(w, "scavenger").size(), 5)
	assert_eq(a[1].train_timer, 0)
	var s := w.spawn_building(0, "shelter", Vector2i(20, 20), false)
	s.progress = 299
	var b := w.spawn_unit(0, "scavenger", Vector2i(19, 20))
	w.step([Commands.assist(0, [b.id], s.id)])
	_run(w, 330)
	assert_eq(_units(w, "scavenger").size(), 7)


func test_rally_moves_new_unit() -> void:
	var a := _setup()
	var w: World = a[0]
	w.step([Commands.rally(0, a[1].id, Vector2i(20, 6)), Commands.train(0, a[1].id, "scavenger")])
	_run(w, 600)
	assert_eq(_units(w, "scavenger")[0].tile, Vector2i(20, 6))


func test_cancel_head_resets_timer() -> void:
	var a := _setup()
	var w: World = a[0]
	w.step([Commands.train(0, a[1].id, "scavenger")])
	_run(w, 50)
	assert_true(a[1].train_timer > 0)
	w.step([Commands.cancel(0, a[1].id)])
	assert_eq(a[1].train_timer, 0)
	assert_eq(w.stock[0].food, 200)


## Walls on every tile of the hub's one-tile ring; returns them (ascending tile order).
func _enclose(w: World, hub: Entity) -> Array:
	var walls: Array = []
	for y in range(hub.tile.y - 1, hub.tile.y + hub.footprint + 1):
		for x in range(hub.tile.x - 1, hub.tile.x + hub.footprint + 1):
			var t := Vector2i(x, y)
			if Gathering.tile_adjacent(t, hub) and not (x >= hub.tile.x and x < hub.tile.x + hub.footprint and y >= hub.tile.y and y < hub.tile.y + hub.footprint):
				walls.append(w.spawn_building(0, "wall", t))
	return walls


func test_enclosed_building_holds_timer_until_ring_opens() -> void:
	var a := _setup()
	var w: World = a[0]
	var hub: Entity = a[1]
	var walls := _enclose(w, hub)
	assert_eq(walls.size(), 16)
	w.step([Commands.train(0, hub.id, "scavenger")])
	_run(w, 320)
	assert_eq(_units(w, "scavenger").size(), 0)
	assert_eq(hub.train_timer, 300)
	assert_eq(hub.queue.size(), 1)
	var gap: Entity = walls[0]
	var gap_tile := gap.tile
	w.remove_entity(gap.id)
	w.step([])
	var s := _units(w, "scavenger")
	assert_eq(s.size(), 1)
	assert_eq(s[0].tile, gap_tile)
	assert_eq(hub.train_timer, 0)


func test_held_unit_does_not_spawn_over_pop_cap() -> void:
	var a := _setup()
	var w: World = a[0]
	var hub: Entity = a[1]
	var walls := _enclose(w, hub)
	for i in 4:
		w.spawn_unit(0, "scavenger", Vector2i(20, 20 + i))
	w.step([Commands.train(0, hub.id, "scavenger")])
	_run(w, 320)
	assert_eq(hub.train_timer, 300)
	var extra := w.spawn_unit(0, "scavenger", Vector2i(25, 25))  # pop now 5/5
	w.remove_entity(walls[0].id)
	_run(w, 5)
	assert_eq(_units(w, "scavenger").size(), 5)
	assert_eq(hub.train_timer, 300)
	w.kill(extra)
	w.step([])
	assert_eq(_units(w, "scavenger").size(), 5)
	assert_eq(hub.train_timer, 0)


func _capped() -> Array:
	var a := _setup()
	var w: World = a[0]
	w.stock[0].food = 1000
	w.stock[0].scrap = 1000
	for i in 5:
		w.spawn_unit(0, "scavenger", Vector2i(1, i))
	return a


func test_research_jumps_pop_blocked_unit() -> void:
	var a := _capped()
	var w: World = a[0]
	w.step([Commands.train(0, a[1].id, "scavenger"), Commands.research(0, a[1].id, "pack_frames")])
	assert_eq(a[1].queue.size(), 2)
	_run(w, 505)
	assert_true(w.has_research(0, "pack_frames"))
	assert_eq(a[1].queue.size(), 1)
	assert_eq(a[1].queue[0], "scavenger")
	assert_eq(_units(w, "scavenger").size(), 5)


func test_blocked_unit_trains_after_pop_frees() -> void:
	var a := _capped()
	var w: World = a[0]
	w.step([Commands.train(0, a[1].id, "scavenger"), Commands.research(0, a[1].id, "pack_frames")])
	_run(w, 505)
	var s := w.spawn_building(0, "shelter", Vector2i(20, 20), false)
	s.progress = 299
	var b := w.spawn_unit(0, "scavenger", Vector2i(19, 20))
	w.step([Commands.assist(0, [b.id], s.id)])
	_run(w, 340)
	assert_eq(_units(w, "scavenger").size(), 7)
	assert_true(a[1].queue.is_empty())


func test_research_alone_and_unblocked_order_unchanged() -> void:
	var a := _setup()
	var w: World = a[0]
	w.stock[0].food = 1000
	w.stock[0].scrap = 1000
	w.step([Commands.train(0, a[1].id, "scavenger"), Commands.research(0, a[1].id, "pack_frames")])
	assert_eq(a[1].queue[0], "scavenger")
	_run(w, 305)
	assert_eq(a[1].queue[0], "pack_frames")
	assert_eq(_units(w, "scavenger").size(), 1)


func test_mid_training_capped_unit_yields_to_research_and_resumes() -> void:
	var a := _setup()
	var w: World = a[0]
	w.stock[0].food = 1000
	w.stock[0].scrap = 1000
	for i in 4:
		w.spawn_unit(0, "scavenger", Vector2i(1, i))
	w.step([Commands.train(0, a[1].id, "scavenger"), Commands.research(0, a[1].id, "pack_frames")])
	_run(w, 100)
	var before: int = a[1].train_timer
	assert_true(before > 0)
	var cap_unit := w.spawn_unit(0, "scavenger", Vector2i(1, 9))  # now capped mid-training
	w.step([])
	assert_eq(a[1].queue[0], "pack_frames")
	assert_eq(a[1].held_timer, before)
	assert_eq(a[1].train_timer, 1)
	_run(w, 499)
	assert_true(w.has_research(0, "pack_frames"))
	assert_eq(a[1].queue[0], "scavenger")
	assert_eq(a[1].train_timer, before)
	assert_eq(a[1].held_timer, 0)
	w.kill(cap_unit)
	var left := 300 - before
	_run(w, left - 1)
	assert_eq(_units(w, "scavenger").size(), 4)
	w.step([])
	assert_eq(_units(w, "scavenger").size(), 5)


func test_only_first_research_jumps_pop_blocked_unit() -> void:
	var a := _capped()
	var w: World = a[0]
	w.stock[0].fuel = 1000
	w.step([Commands.train(0, a[1].id, "scavenger"), Commands.research(0, a[1].id, "pack_frames"),
		Commands.research(0, a[1].id, "salvage_tools")])
	assert_eq(a[1].queue.size(), 3)
	_run(w, 5)
	assert_eq(a[1].queue[0], "pack_frames")
	assert_eq(a[1].queue[1], "scavenger")
	assert_eq(a[1].queue[2], "salvage_tools")
	assert_true(not w.has_research(0, "salvage_tools"))


func test_cancel_pops_last_after_jump() -> void:
	var a := _capped()
	var w: World = a[0]
	w.step([Commands.train(0, a[1].id, "scavenger"), Commands.research(0, a[1].id, "pack_frames")])
	_run(w, 10)
	assert_eq(a[1].queue[0], "pack_frames")
	w.step([Commands.cancel(0, a[1].id)])
	assert_eq(a[1].queue.size(), 1)
	assert_eq(a[1].queue[0], "pack_frames")
