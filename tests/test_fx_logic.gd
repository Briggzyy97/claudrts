extends TestCase


func _of(events: Array, type: String) -> Array:
	return events.filter(func(ev): return ev.type == type)


## Steps the world once and diffs for `player`.
func _tick(w: World, fx: FxLogic, player: int, cmds: Array = []) -> Array:
	w.step(cmds)
	return fx.diff(w, player)


func test_shot_event_from_cooldown() -> void:
	var w := World.new(GameMap.new(40), 2)
	var c := w.spawn_unit(0, "crossbow", Vector2i(5, 5))
	var t := w.spawn_unit(1, "militia", Vector2i(8, 5))
	var fx := FxLogic.new()
	fx.diff(w, 0)
	var shots := 0
	var evs := _tick(w, fx, 0, [Commands.attack(0, [c.id], t.id)])
	for i in 60:
		var mine := _of(evs, "shot").filter(func(ev): return ev.from_id == c.id)
		if not mine.is_empty():
			assert_eq(mine.size(), 1)
			assert_true(mine[0].ranged)
			assert_eq(mine[0].to_id, t.id)
			assert_eq(mine[0].from, Vector2(c.pos))
			shots += 1
			break
		evs = _tick(w, fx, 0)
	assert_eq(shots, 1, "crossbow fired once")


func test_melee_shot_not_ranged() -> void:
	var w := World.new(GameMap.new(40), 2)
	var m := w.spawn_unit(0, "militia", Vector2i(5, 5))
	var t := w.spawn_unit(1, "scavenger", Vector2i(6, 5))
	var fx := FxLogic.new()
	fx.diff(w, 0)
	var found := false
	var evs := _tick(w, fx, 0, [Commands.attack(0, [m.id], t.id)])
	for i in 60:
		for ev in _of(evs, "shot"):
			if ev.from_id == m.id:
				assert_false(ev.ranged)
				found = true
		if found:
			break
		evs = _tick(w, fx, 0)
	assert_true(found, "militia shot seen")


func test_hit_and_died() -> void:
	var w := World.new(GameMap.new(40), 2)
	var m := w.spawn_unit(0, "militia", Vector2i(5, 5))
	var t := w.spawn_unit(1, "scavenger", Vector2i(6, 5))
	var fx := FxLogic.new()
	fx.diff(w, 0)
	var hits := 0
	var died: Array = []
	var last_pos := Vector2(t.pos)
	var evs := _tick(w, fx, 0, [Commands.attack(0, [m.id], t.id)])
	for i in 600:
		hits += _of(evs, "hit").size()
		died.append_array(_of(evs, "died"))
		if not died.is_empty():
			break
		if w.entities.has(t.id):
			last_pos = Vector2(t.pos)
		evs = _tick(w, fx, 0)
	assert_true(hits > 0, "hit events")
	assert_eq(died.size(), 1)
	assert_eq(died[0].id, t.id)
	assert_eq(died[0].at, last_pos)


func test_destroyed_and_completed() -> void:
	var w := World.new(GameMap.new(40), 2)
	var b := w.spawn_building(0, "barracks", Vector2i(5, 5))
	var fx := FxLogic.new()
	fx.diff(w, 0)
	w.remove_entity(b.id)
	var evs := _tick(w, fx, 0)
	var d := _of(evs, "destroyed")
	assert_eq(d.size(), 1)
	assert_eq(d[0].footprint, 3)
	assert_eq(d[0].at, Vector2(b.pos))
	# Construction finishing.
	var site := w.spawn_building(0, "wall", Vector2i(12, 12), false)
	var s := w.spawn_unit(0, "scavenger", Vector2i(11, 12))
	var bt: int = Defs.building_def("wall")["build_ticks"]
	site.progress = bt - 3
	s.order = "build"
	s.target_id = site.id
	fx.diff(w, 0)
	var done: Array = []
	for i in 20:
		done.append_array(_of(_tick(w, fx, 0), "completed"))
	assert_true(site.complete)
	assert_eq(done.size(), 1)
	assert_eq(done[0].footprint, 1)


func test_no_fx_in_fog() -> void:
	var w := World.new(GameMap.new(40), 2)
	w.spawn_unit(0, "scavenger", Vector2i(2, 2))  # player 0 sees only its corner
	var m := w.spawn_unit(1, "militia", Vector2i(30, 30))
	var n := w.spawn_unit(-1, "warden", Vector2i(31, 30))
	var fx0 := FxLogic.new()
	var fx1 := FxLogic.new()
	w.step([])
	fx0.diff(w, 0)
	fx1.diff(w, 1)
	var n0 := 0
	var n1 := 0
	w.step([Commands.attack(1, [m.id], n.id)])
	for i in 300:
		n0 += fx0.diff(w, 0).size()
		n1 += fx1.diff(w, 1).size()
		w.step([])
	assert_eq(n0, 0, "player 0 sees nothing in fog")
	assert_true(n1 > 0, "player 1 sees its own fight")


func test_resource_removal_no_fx() -> void:
	var w := World.new(GameMap.new(40), 2)
	var r := w.spawn_resource("scrap_heap", Vector2i(5, 5))
	w.spawn_unit(0, "scavenger", Vector2i(6, 6))
	var fx := FxLogic.new()
	w.step([])
	fx.diff(w, 0)
	w.remove_entity(r.id)
	assert_eq(_tick(w, fx, 0), [])


func test_dust_throttled() -> void:
	var w := World.new(GameMap.new(40), 2)
	var u := w.spawn_unit(0, "militia", Vector2i(5, 5))
	var fx := FxLogic.new()
	fx.diff(w, 0)
	var evs := _tick(w, fx, 0, [Commands.move(0, [u.id], Vector2i(30, 5))])
	var dust_ticks: Array = []
	for i in 40:
		if not _of(evs, "dust").is_empty():
			assert_eq(_of(evs, "dust").size(), 1)
			dust_ticks.append(w.tick)
		evs = _tick(w, fx, 0)
	assert_true(dust_ticks.size() >= 5, "some dust while walking")
	for i in range(1, dust_ticks.size()):
		assert_true(dust_ticks[i] - dust_ticks[i - 1] >= 4, "throttled")
	# Teleport: a still unit moved 10 tiles in one tick makes no dust.
	var v := w.spawn_unit(0, "militia", Vector2i(5, 20))
	for i in 6:
		_tick(w, fx, 0)
	v.pos += Vector2i(10000, 0)
	var tp := fx.diff(w, 0)
	assert_true(_of(tp, "dust").filter(func(ev): return ev.at == Vector2(v.pos)).is_empty())


func test_damaged_and_working() -> void:
	var w := World.new(GameMap.new(40), 2)
	var b := w.spawn_building(0, "scrapyard", Vector2i(5, 5))
	b.hp = b.max_hp * 40 / 100
	var bar := w.spawn_building(0, "barracks", Vector2i(10, 5))
	bar.queue.append("militia")
	var idle := w.spawn_building(0, "shelter", Vector2i(15, 5))
	var foe := w.spawn_building(1, "barracks", Vector2i(32, 32))
	foe.hp = foe.max_hp / 4
	foe.queue.append("militia")
	w.step([])
	var fx := FxLogic.new()
	var dmg := fx.damaged_buildings(w, 0)
	var work := fx.working_buildings(w, 0)
	assert_true(dmg.has(b.id))
	assert_false(dmg.has(bar.id))
	assert_true(work.has(bar.id))
	assert_false(work.has(idle.id))
	assert_false(dmg.has(foe.id))
	assert_false(work.has(foe.id))


func test_projectile_retargets_to_last_seen() -> void:
	var w := World.new(GameMap.new(40), 2)
	var c := w.spawn_unit(0, "crossbow", Vector2i(5, 5))
	var t := w.spawn_unit(1, "militia", Vector2i(10, 5))
	w.step([])
	var fx := FxView.new()
	fx.player = 0
	fx.play([{"type": "shot", "from": Vector2(c.pos), "to_id": t.id, "to": Vector2(t.pos), "ranged": true}], w)
	assert_eq(fx.projectile_count(), 1)
	var seen := EntityView.to_world(Vector2(t.pos))
	assert_true(Vector2(fx.projectile_goal(0).x, fx.projectile_goal(0).z).distance_to(Vector2(seen.x, seen.z)) < 0.01)
	# The target walks into fog: the bolt keeps flying at the last visible position.
	t.pos = Vector2i(35500, 35500)
	t.prev_pos = t.pos
	fx.advance(0.01, w)
	var g := fx.projectile_goal(0)
	assert_true(Vector2(g.x, g.z).distance_to(Vector2(seen.x, seen.z)) < 0.01)
	fx.free()


func test_melee_shot_has_no_projectile_and_caps() -> void:
	var w := World.new(GameMap.new(40), 2)
	var m := w.spawn_unit(0, "militia", Vector2i(5, 5))
	w.step([])
	var fx := FxView.new()
	fx.player = 0
	fx.play([{"type": "shot", "from": Vector2(m.pos), "to_id": m.id, "to": Vector2(m.pos), "ranged": false}], w)
	assert_eq(fx.projectile_count(), 0)
	var evs: Array = []
	for i in 200:
		evs.append({"type": "hit", "at": Vector2(5500, 5500)})
		evs.append({"type": "dust", "at": Vector2(5500, 5500)})
		evs.append({"type": "shot", "from": Vector2(m.pos), "to_id": m.id, "to": Vector2(9500, 5500), "ranged": true})
		evs.append({"type": "destroyed", "at": Vector2(5500, 5500), "footprint": 2})
	fx.play(evs, w)
	assert_true(fx.projectile_count() <= FxView.MAX_PROJECTILES)
	assert_true(fx.count("spark") <= FxView.MAX_SPARKS)
	assert_true(fx.count("dust") <= FxView.MAX_DUST)
	assert_true(fx.count("debris") <= FxView.MAX_DEBRIS)
	fx.free()


func test_projectile_ignores_teleported_target() -> void:
	var w := World.new(GameMap.new(40), 2)
	var c := w.spawn_unit(0, "crossbow", Vector2i(5, 5))
	var t := w.spawn_unit(0, "militia", Vector2i(10, 5))  # own: always seen
	w.step([])
	var fx := FxView.new()
	fx.player = 0
	fx.play([{"type": "shot", "from": Vector2(c.pos), "to_id": t.id, "to": Vector2(t.pos), "ranged": true}], w)
	var before := fx.projectile_goal(0)
	t.pos += Vector2i(10000, 0)  # Rail Link jump: still seen, 10 tiles away
	t.prev_pos = t.pos
	fx.advance(0.01, w)
	assert_eq(fx.projectile_goal(0), before)
	t.pos += Vector2i(0, 50)  # walking afterwards does not resume homing either
	t.prev_pos = t.pos - Vector2i(0, 50)
	fx.advance(0.01, w)
	assert_eq(fx.projectile_goal(0), before)
	fx.free()


func test_effects_pooled_and_capped() -> void:
	var w := World.new(GameMap.new(40), 2)
	w.step([])
	var fx := FxView.new()
	fx.player = 0
	var evs: Array = []
	for i in 300:
		evs.append({"type": "dust", "at": Vector2(5500 + i, 5500)})
	fx.play(evs, w)
	var cap := FxView.MAX_PROJECTILES + FxView.MAX_SPARKS + FxView.MAX_DUST + FxView.MAX_DEBRIS \
			+ FxView.MAX_PUFFS + FxView.MAX_SMOKE
	assert_true(fx.get_child_count() <= cap, "children within caps")
	assert_true(fx.count("dust") <= FxView.MAX_DUST)
	var first := {}
	for ch in fx.get_children():
		first[ch.get_instance_id()] = true
	for round in 5:
		fx.advance(0.3, w)
		fx.play(evs, w)
	assert_true(fx.get_child_count() <= cap, "still within caps")
	for ch in fx.get_children():
		assert_true(first.has(ch.get_instance_id()), "dust nodes reused, not reallocated")
	fx.free()
