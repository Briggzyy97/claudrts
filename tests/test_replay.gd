extends TestCase


func test_replay_identical_runs() -> void:
	var sched := Replay.sample_schedule(MatchSetup.create(21))
	assert_eq(Replay.run(21, sched, 2400), Replay.run(21, sched, 2400))


func test_replay_diverges_with_different_commands() -> void:
	var sched := Replay.sample_schedule(MatchSetup.create(21))
	var other := sched.duplicate(true)
	other.erase(300)
	assert_ne(Replay.run(21, sched, 2400), Replay.run(21, other, 2400))


func test_economy_progresses_in_replay() -> void:
	var w := MatchSetup.create(21)
	var sched := Replay.sample_schedule(w)
	for t in 2400:
		w.step(sched.get(t, []))
	assert_true(w.stock[0].scrap > 200)
	assert_true(w.stock[1].food > 200)
