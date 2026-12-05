extends TestCase


func _setup() -> Array:
	var w := World.new(GameMap.new(40), 2)
	var hub := w.spawn_building(0, "hub", Vector2i(2, 2))
	var ws := w.spawn_building(0, "workshop", Vector2i(10, 2))
	w.stock[0] = {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 200}
	return [w, hub, ws]


func _run(w: World, n: int) -> void:
	for i in n:
		w.step([])


func test_research_completes_and_records() -> void:
	var a := _setup()
	var w: World = a[0]
	w.step([Commands.research(0, a[2].id, "scrap_plating")])
	assert_eq(w.stock[0].scrap, 1850)
	_run(w, 798)
	assert_false(w.has_research(0, "scrap_plating"))
	_run(w, 2)
	assert_true(w.has_research(0, "scrap_plating"))


func test_research_rejections_charge_nothing() -> void:
	var a := _setup()
	var w: World = a[0]
	var hub: Entity = a[1]
	var ws: Entity = a[2]
	w.step([Commands.research(0, ws.id, "heavy_plating")])  # prerequisite missing
	w.step([Commands.research(0, hub.id, "honed_edges")])  # wrong building
	w.step([Commands.research(0, ws.id, "nonsense")])
	assert_eq(w.stock[0], {"food": 2000, "scrap": 2000, "fuel": 2000, "tech": 200})
	w.step([Commands.research(0, ws.id, "honed_edges")])
	var s: int = w.stock[0].scrap
	var ws2 := w.spawn_building(0, "workshop", Vector2i(20, 2))
	w.step([Commands.research(0, ws.id, "honed_edges"), Commands.research(0, ws2.id, "honed_edges")])
	assert_eq(w.stock[0].scrap, s)
	assert_eq(ws.queue.size() + ws2.queue.size(), 1)


func test_malformed_research_ignored() -> void:
	var a := _setup()
	var w: World = a[0]
	w.step([{"type": "research", "player": 0}, {"type": "research", "player": 0, "building": "x", "research": 5},
			{"type": "research", "player": 0, "building": a[2].id, "research": null},
			{"type": "research", "player": 1, "building": a[2].id, "research": "honed_edges"}])
	assert_eq(a[2].queue.size(), 0)


func test_prerequisite_unlocks_after_completion() -> void:
	var a := _setup()
	var w: World = a[0]
	var ws: Entity = a[2]
	w.step([Commands.research(0, ws.id, "scrap_plating")])
	w.step([Commands.research(0, ws.id, "heavy_plating")])
	assert_eq(ws.queue.size(), 1)
	_run(w, 800)
	w.step([Commands.research(0, ws.id, "heavy_plating")])
	assert_eq(ws.queue, ["heavy_plating"] as Array[String])


func test_cancel_refunds_and_destroyed_loses() -> void:
	var a := _setup()
	var w: World = a[0]
	var ws: Entity = a[2]
	w.step([Commands.research(0, ws.id, "tension_strings")])
	w.step([Commands.cancel(0, ws.id)])
	assert_eq(w.stock[0].scrap, 2000)
	assert_eq(w.stock[0].fuel, 2000)
	w.step([Commands.research(0, ws.id, "tension_strings")])
	w.damage(ws, 5000, -1)
	w.step([])
	assert_eq(w.stock[0].scrap, 1900)
	var ws2 := w.spawn_building(0, "workshop", Vector2i(20, 2))
	w.step([Commands.research(0, ws2.id, "tension_strings")])
	assert_eq(ws2.queue.size(), 1)


func test_mixed_queue_order_and_pop() -> void:
	var a := _setup()
	var w: World = a[0]
	var hub: Entity = a[1]
	for i in 5:
		w.spawn_unit(0, "scavenger", Vector2i(30, i))  # pop 5/5
	w.step([Commands.research(0, hub.id, "pack_frames"), Commands.train(0, hub.id, "scavenger")])
	_run(w, 520)
	assert_true(w.has_research(0, "pack_frames"))
	assert_eq(hub.queue, ["scavenger"] as Array[String])


func test_already_researched_rejected() -> void:
	var a := _setup()
	var w: World = a[0]
	var hub: Entity = a[1]
	w.researched[0]["pack_frames"] = true
	w.step([Commands.research(0, hub.id, "pack_frames")])
	assert_eq(hub.queue.size(), 0)
