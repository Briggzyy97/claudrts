extends TestCase


func _walk(speed: float, seed_v: int) -> Dictionary:
	return {"moving": true, "speed": speed, "attacking": false, "attack_phase": 1.0, "gathering": false, "seed": seed_v}


func test_idle_no_bob() -> void:
	var s := {"moving": false, "speed": 0.0, "attacking": false, "attack_phase": 1.0, "gathering": false, "seed": 3}
	for t in [0.0, 0.37, 5.5]:
		var p := UnitAnimator.pose(s, t)
		assert_eq(p.offset, Vector3.ZERO)
		assert_eq(p.tilt, 0.0)
		assert_eq(p.lunge, 0.0)


func test_walk_bob_periodic() -> void:
	var speed := 1.1
	var period := 0.5 / maxf(speed, 0.5)
	for t in [0.0, 0.13, 0.4, 1.7]:
		var a := UnitAnimator.pose(_walk(speed, 2), t)
		var b := UnitAnimator.pose(_walk(speed, 2), t + period)
		assert_true(a.offset.y >= 0.0 and a.offset.y <= 0.06 + 0.0001)
		assert_true(absf(a.offset.y - b.offset.y) < 0.0001)
		assert_true(absf(a.tilt - b.tilt) < 0.0001)


func test_attack_lunge() -> void:
	var s := {"moving": false, "speed": 0.0, "attacking": true, "attack_phase": 0.05, "gathering": false, "seed": 1}
	assert_true(UnitAnimator.pose(s, 1.0).lunge > 0.0)
	s["attack_phase"] = 0.5
	assert_eq(UnitAnimator.pose(s, 1.0).lunge, 0.0)


func test_seed_desyncs() -> void:
	var a := UnitAnimator.pose(_walk(1.0, 1), 0.3)
	var b := UnitAnimator.pose(_walk(1.0, 2), 0.3)
	assert_true(a.offset != b.offset)


func test_teleport_not_walking() -> void:
	assert_false(UnitAnimator.is_moving(Vector2i(0, 0), Vector2i(5000, 0)))
	assert_true(UnitAnimator.is_moving(Vector2i(0, 0), Vector2i(60, 0)))
	assert_false(UnitAnimator.is_moving(Vector2i(7, 7), Vector2i(7, 7)))


func _corpses(ev: EntityView) -> int:
	var n := 0
	for c in ev.get_children():
		if c is CorpseView:
			n += c.get_child_count()
	return n


func test_corpse_only_when_visible() -> void:
	var w := World.new(GameMap.new(60), 2)
	w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	var near := w.spawn_unit(1, "scavenger", Vector2i(8, 5))
	var far := w.spawn_unit(1, "scavenger", Vector2i(40, 40))
	w.step([])
	var ev := EntityView.new()
	ev.player = 0
	ev.sync(w, 1.0, 0.0)
	w.remove_entity(near.id)
	w.remove_entity(far.id)
	ev.sync(w, 1.0, 0.1)
	assert_eq(_corpses(ev), 1)
	ev.free()


func test_corpse_cap() -> void:
	var cv := CorpseView.new()
	var mesh := BoxMesh.new()
	for i in 70:
		cv.spawn(mesh, null, Transform3D.IDENTITY)
	assert_eq(cv.get_child_count(), 60)
	cv.free()


func test_ranged_recoil_and_ease() -> void:
	var s := {"moving": false, "speed": 0.0, "attacking": true, "attack_phase": 0.05, "gathering": false, "seed": 1, "ranged": true}
	var l: float = UnitAnimator.pose(s, 0.0).lunge
	assert_true(l < 0.0 and l >= -0.05)
	s["ranged"] = false
	var f0: float = UnitAnimator.pose(s, 0.0).lunge
	s["attack_phase"] = 0.1
	assert_true(UnitAnimator.pose(s, 0.0).lunge > f0)  # eased in, peak at 0.1


func test_is_ranged() -> void:
	for t in ["crossbow", "sentinel"]:
		assert_true(UnitAnimator.is_ranged(t))
	for t in ["militia", "warden", "scavenger"]:
		assert_false(UnitAnimator.is_ranged(t))
