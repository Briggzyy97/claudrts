extends TestCase


func test_enemy_unit_hidden_outside_vision() -> void:
	var w := World.new(GameMap.new(60), 2)
	w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	var near := w.spawn_unit(1, "scavenger", Vector2i(8, 5))
	var far := w.spawn_unit(1, "scavenger", Vector2i(40, 40))
	w.step([])
	assert_true(ViewRules.entity_visible_to(w, 0, near))
	assert_false(ViewRules.entity_visible_to(w, 0, far))


func test_enemy_building_stays_shown_once_explored() -> void:
	var w := World.new(GameMap.new(60), 2)
	var u := w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	var b := w.spawn_building(1, "barracks", Vector2i(9, 5))
	w.step([])
	w.step([Commands.move(0, [u.id], Vector2i(50, 50))])
	for i in 900:
		w.step([])
	assert_false(w.is_visible(0, Vector2i(9, 5)))
	assert_true(ViewRules.entity_visible_to(w, 0, b))


func test_fog_values() -> void:
	var w := World.new(GameMap.new(60), 1)
	w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	w.step([])
	assert_eq(ViewRules.fog_value(w, 0, Vector2i(5, 5)), 255)
	assert_eq(ViewRules.fog_value(w, 0, Vector2i(50, 50)), 0)


func test_health_bar_rules() -> void:
	var e := Entity.new()
	e.kind = "unit"
	e.hp = 10
	e.max_hp = 10
	assert_false(ViewRules.show_health_bar(e, false))
	assert_true(ViewRules.show_health_bar(e, true))
	e.hp = 9
	assert_true(ViewRules.show_health_bar(e, false))


func test_fog_bytes_match_fog_value() -> void:
	var w := World.new(GameMap.new(30), 1)
	var u := w.spawn_unit(0, "scavenger", Vector2i(5, 5))
	w.step([])
	w.step([Commands.move(0, [u.id], Vector2i(25, 5))])
	for i in 300:
		w.step([])
	var out := PackedByteArray()
	ViewRules.fog_bytes(w, 0, out)
	assert_eq(out.size(), 30 * 30)
	for t in [Vector2i(5, 5), Vector2i(25, 5), Vector2i(25, 25), Vector2i(0, 0)]:
		assert_eq(int(out[t.y * 30 + t.x]), ViewRules.fog_value(w, 0, t))
	assert_eq(ViewRules.fog_value(w, 0, Vector2i(5, 5)), 128)
