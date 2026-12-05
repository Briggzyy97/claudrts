extends TestCase
## Idle worker list and cycling.


# ids: 1 hub, 2 scav (idle), 3 scav (gathering), 4 militia (idle), 5 scav (idle), 6 enemy scav
func _w() -> World:
	var w := World.new(GameMap.new(60), 2)
	w.spawn_building(0, "hub", Vector2i(1, 1))
	w.spawn_unit(0, "scavenger", Vector2i(6, 6))
	w.spawn_unit(0, "scavenger", Vector2i(8, 6)).order = "gather"
	w.spawn_unit(0, "militia", Vector2i(10, 6))
	w.spawn_unit(0, "scavenger", Vector2i(12, 6))
	w.spawn_unit(1, "scavenger", Vector2i(30, 30))
	return w


func test_idle_list_excludes_busy_military_enemy_pending():
	var w := _w()
	assert_eq(IdleLogic.idle_workers(w, 0), [2, 5])
	w.get_entity(5).path_pending = true
	assert_eq(IdleLogic.idle_workers(w, 0), [2], "pending path excluded")
	w.get_entity(5).path_pending = false
	w.get_entity(5).path = [Vector2i(13, 6)] as Array[Vector2i]
	assert_eq(IdleLogic.idle_workers(w, 0), [2], "moving path excluded")
	w.get_entity(2).order = "move"
	assert_eq(IdleLogic.idle_workers(w, 0), [], "move order excluded")
	assert_eq(IdleLogic.idle_workers(w, 1), [6])


func test_dead_worker_dropped():
	var w := _w()
	w.remove_entity(2)
	assert_eq(IdleLogic.idle_workers(w, 0), [5])


func test_next_after_cycles_and_wraps():
	assert_eq(IdleLogic.next_after([2, 5, 9], -1), 2)
	assert_eq(IdleLogic.next_after([2, 5, 9], 2), 5)
	assert_eq(IdleLogic.next_after([2, 5, 9], 3), 5, "id not in list")
	assert_eq(IdleLogic.next_after([2, 5, 9], 9), 2, "wraps")
	assert_eq(IdleLogic.next_after([2], 2), 2)
	assert_eq(IdleLogic.next_after([], 4), -1)
