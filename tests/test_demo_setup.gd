extends TestCase


func _count(w: World, p: int, t: String) -> int:
	var n := 0
	for id in w.sorted_ids():
		var e: Entity = w.entities[id]
		if e.owner == p and e.type == t:
			n += 1
	return n


func test_battle_setup_is_symmetric_and_fights() -> void:
	var w := MatchSetup.create(5)
	var cmds := DemoSetup.battle(w)
	assert_eq(_count(w, 0, "militia"), 8)
	assert_eq(_count(w, 1, "militia"), 8)
	assert_eq(_count(w, 0, "crossbow"), 4)
	assert_eq(_count(w, 1, "crossbow"), 4)
	w.step(cmds)
	for i in 600:
		w.step([])
	assert_true(_count(w, 0, "militia") + _count(w, 1, "militia") < 16)


func test_raid_targets_enemy_hub() -> void:
	var w := MatchSetup.create(5)
	var cmds := DemoSetup.raid_commands(w, 1)
	assert_eq(cmds.size(), 1)
	assert_eq(cmds[0].type, "attack")
	assert_eq(w.get_entity(cmds[0].target).owner, 0)
	assert_eq(w.get_entity(cmds[0].target).type, "hub")
	assert_eq(cmds[0].units.size(), 6)
	assert_eq(_count(w, 1, "militia"), 6)
