extends TestCase
## Under-attack alert derivation (AlertLog) against real World damage.


func _w() -> World:
	return World.new(GameMap.new(80), 2)


func _hit(w: World, victim: Entity, attacker_tile: Vector2i) -> void:
	var m := w.spawn_unit(1, "militia", attacker_tile)
	w.step([Commands.attack(1, [m.id], victim.id)])
	for i in 80:
		w.step([])
		if victim.hp < victim.max_hp:
			break


func test_own_unit_damage_alerts_once_with_tile_and_kind() -> void:
	var w := _w()
	var s := w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	var log := AlertLog.new()
	assert_eq(log.update(w, 0, w.tick).size(), 0)
	_hit(w, s, Vector2i(11, 10))
	assert_true(s.hp < s.max_hp, "real damage dealt")
	var a := log.update(w, 0, w.tick)
	assert_eq(a.size(), 1)
	assert_eq(a[0].kind, "unit")
	assert_eq(a[0].tile, Vector2i(10, 10))
	assert_eq(log.latest.tile, Vector2i(10, 10))
	assert_eq(AlertLog.banner_text("unit"), "Your units are under attack")


func test_building_alert_kind() -> void:
	var w := _w()
	var b := w.spawn_building(0, "barracks", Vector2i(10, 10))
	var log := AlertLog.new()
	log.update(w, 0, w.tick)
	_hit(w, b, Vector2i(14, 10))
	var a := log.update(w, 0, w.tick)
	assert_eq(a.size(), 1)
	assert_eq(a[0].kind, "building")
	assert_eq(a[0].tile, Vector2i(11, 11))
	assert_eq(AlertLog.banner_text("building"), "Your base is under attack")


func test_nearby_damage_within_window_throttled_then_allowed_after() -> void:
	var w := _w()
	var s1 := w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	var s2 := w.spawn_unit(0, "scavenger", Vector2i(17, 14))  # Chebyshev 7
	var log := AlertLog.new()
	log.update(w, 0, 0)
	s1.hp -= 3
	assert_eq(log.update(w, 0, 10).size(), 1)
	s2.hp -= 3
	assert_eq(log.update(w, 0, 100).size(), 0, "within 8 tiles and 10 s")
	s2.hp -= 3
	assert_eq(log.update(w, 0, 215).size(), 1, "after the 200-tick window")


func test_far_damage_alerts_again() -> void:
	var w := _w()
	var s1 := w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	var s2 := w.spawn_unit(0, "scavenger", Vector2i(19, 10))  # Chebyshev 9
	var log := AlertLog.new()
	log.update(w, 0, 0)
	s1.hp -= 3
	assert_eq(log.update(w, 0, 10).size(), 1)
	s2.hp -= 3
	var a := log.update(w, 0, 20)
	assert_eq(a.size(), 1)
	assert_eq(log.latest.tile, Vector2i(19, 10))


func test_enemy_and_neutral_damage_never_alerts() -> void:
	var w := _w()
	var e := w.spawn_unit(1, "scavenger", Vector2i(30, 30))
	var r := w.spawn_resource("scrap_heap", Vector2i(40, 40))
	w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	var log := AlertLog.new()
	log.update(w, 0, 0)
	e.hp -= 5
	r.hp -= 1
	assert_eq(log.update(w, 0, 10).size(), 0)
	assert_eq(log.latest, {})


func test_healing_and_friendly_fire_do_not_alert() -> void:
	var w := _w()
	var s := w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	var f := w.spawn_unit(0, "militia", Vector2i(12, 10))
	var log := AlertLog.new()
	s.hp -= 4
	log.update(w, 0, 0)  # first sight: baseline already damaged, no alert
	s.hp += 3
	assert_eq(log.update(w, 0, 10).size(), 0, "heal")
	s.hp -= 1
	s.last_attacker = f.id  # own unit as attacker is not hostile
	assert_eq(log.update(w, 0, 20).size(), 0, "own attacker")


func test_one_shot_killed_unit_alerts_at_last_tile() -> void:
	var w := _w()
	var s := w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	var log := AlertLog.new()
	log.update(w, 0, 0)
	w.remove_entity(s.id)
	var a := log.update(w, 0, 1)
	assert_eq(a.size(), 1)
	assert_eq([a[0].kind, a[0].tile], ["unit", Vector2i(10, 10)])
	assert_eq(log.latest.tile, Vector2i(10, 10))


func test_real_gathering_depleting_a_farm_does_not_alert() -> void:
	var w := _w()
	w.spawn_building(0, "hub", Vector2i(1, 1))
	var f := w.spawn_building(0, "farm", Vector2i(6, 1))
	f.amount = 3
	var u := w.spawn_unit(0, "scavenger", Vector2i(5, 1))
	var log := AlertLog.new()
	w.step([Commands.gather(0, [u.id], f.id)])
	var alerts := 0
	for i in 600:
		w.step([])
		alerts += log.update(w, 0, w.tick).size()
	assert_eq(w.get_entity(f.id), null, "farm depleted and removed")
	assert_eq(alerts, 0)


func test_building_destroyed_under_attack_alerts() -> void:
	var w := _w()
	var rax := w.spawn_building(0, "barracks", Vector2i(40, 40))
	var f := w.spawn_unit(0, "militia", Vector2i(20, 20))
	var log := AlertLog.new()
	log.update(w, 0, 0)
	rax.hp -= 10
	rax.last_attacker = f.id  # own attacker: this hit raises no alert itself
	assert_eq(log.update(w, 0, 100).size(), 0)
	w.remove_entity(rax.id)
	var a := log.update(w, 0, 130)  # 30 ticks after the hit
	assert_eq(a.size(), 1)
	assert_eq([a[0].kind, a[0].tile], ["building", Vector2i(41, 41)])  # footprint centre


func test_farm_damaged_long_ago_then_emptied_does_not_alert() -> void:
	var w := _w()
	var farm := w.spawn_building(0, "farm", Vector2i(40, 40))
	var log := AlertLog.new()
	log.update(w, 0, 0)
	farm.hp -= 10  # an old raid
	farm.last_attacker = -1
	log.update(w, 0, 10)
	log.update(w, 0, 400)
	w.remove_entity(farm.id)  # gathered to empty much later
	assert_eq(log.update(w, 0, 401).size(), 0)
	assert_eq(log.latest.get("kind", ""), "building", "only the original hit alert")


func test_full_hp_building_removed_does_not_alert() -> void:
	var w := _w()
	var rax := w.spawn_building(0, "barracks", Vector2i(40, 40))
	var log := AlertLog.new()
	log.update(w, 0, 0)
	w.remove_entity(rax.id)
	assert_eq(log.update(w, 0, 1).size(), 0)


func test_captured_enclave_alerts() -> void:
	var w := _w()
	var en := w.spawn_building(0, "signal_keepers", Vector2i(30, 30))
	var log := AlertLog.new()
	log.update(w, 0, 0)
	en.owner = 1
	var a := log.update(w, 0, 1)
	assert_eq(a.size(), 1)
	assert_eq([a[0].kind, a[0].tile], ["enclave", Vector2i(31, 31)])
	assert_eq(AlertLog.banner_text("enclave"), "Enclave lost")


func test_owner_flipped_non_enclave_is_not_enclave_lost() -> void:
	var w := _w()
	var sc := w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	var log := AlertLog.new()
	log.update(w, 0, 0)
	sc.owner = 1
	var a := log.update(w, 0, 1)
	assert_eq(a.size(), 1)
	assert_eq(a[0].kind, "unit")


func test_same_tick_update_is_skipped() -> void:
	var w := _w()
	var s := w.spawn_unit(0, "scavenger", Vector2i(10, 10))
	var log := AlertLog.new()
	log.update(w, 0, 5)
	w.remove_entity(s.id)
	assert_eq(log.update(w, 0, 5).size(), 0, "tick not advanced")
	assert_eq(log.update(w, 0, 6).size(), 1)
