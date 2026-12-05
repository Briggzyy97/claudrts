extends TestCase


func test_driver_runs_ticks_for_elapsed_time():
	var d := SimDriver.new(MatchSetup.create(1))
	assert_eq(d.advance(0.1), 2)
	assert_eq(d.world.tick, 2)


func test_driver_caps_ticks_per_frame():
	var d := SimDriver.new(MatchSetup.create(1))
	assert_eq(d.advance(2.0), 5)
	assert_eq(d.advance(0.0), 0)


func test_driver_delivers_queued_commands_once():
	var w := MatchSetup.create(1)
	var d := SimDriver.new(w)
	var u: Entity = w.entities.values().filter(func(e): return e.kind == "unit" and e.owner == 0)[0]
	d.queue(Commands.move(0, [u.id], Vector2i(64, 64)))
	d.advance(0.05)
	assert_eq(u.order, "move")
	assert_eq(d.pending.size(), 0)


func test_driver_calls_on_tick_after_each_step():
	var w := MatchSetup.create(1)
	var d := SimDriver.new(w)
	var ticks: Array = []
	d.on_tick = func() -> void: ticks.append(w.tick)  # capturing d would be a ref cycle
	d.advance(0.15)
	assert_eq(ticks, [1, 2, 3])
