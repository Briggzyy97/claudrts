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
	assert_true(w.stock[0].scrap > 150)  # replay spends 50 scrap on salvage_tools at tick 1200
	assert_true(w.stock[1].food > 200)


## Golden hash: pins the whole simulation's behaviour for seed 21. Any change to sim
## behaviour (rules, pathfinding, map generation, tie-breaks) changes this value; update
## it deliberately, and only after confirming the new behaviour is intended.
const GOLDEN_HASH_SEED21_T2400 := 3304599120


func test_golden_hash() -> void:
	var h := Replay.run(21, Replay.sample_schedule(MatchSetup.create(21)), 2400)
	assert_eq(h, GOLDEN_HASH_SEED21_T2400)


## Same idea for the extended schedule (shelter, train, attack) over 3000 ticks.
const GOLDEN_HASH_SEED21_T3000 := 2141157482


func test_golden_hash_3000() -> void:
	var h := Replay.run(21, Replay.sample_schedule(MatchSetup.create(21)), 3000)
	assert_eq(h, GOLDEN_HASH_SEED21_T3000)


func test_replay_completes_shelter_and_raises_pop_cap() -> void:
	var w := MatchSetup.create(21)
	var sched := Replay.sample_schedule(w)
	for t in 3000:
		w.step(sched.get(t, []))
	var done := 0
	for id in w.sorted_ids():
		var e: Entity = w.get_entity(id)
		if e.kind == "building" and e.type == "shelter" and e.owner == 0 and e.complete:
			done += 1
	assert_eq(done, 1)
	assert_eq(Economy.pop_cap(w, 0), 10)


## The tick-1200 research order is affordable in the replay (food 150, scrap 190 at that
## tick) and finishes by tick 1800, so it must be researched by tick 3000.
func test_replay_completes_salvage_tools() -> void:
	var w := MatchSetup.create(21)
	var sched := Replay.sample_schedule(w)
	for t in 3000:
		w.step(sched.get(t, []))
	assert_true(w.researched[0].has("salvage_tools"))


func _is_enclave(e: Entity) -> bool:
	return e.kind == "building" and Defs.BUILDINGS[e.type].get("enclave", false)


func test_replay_world_has_enclaves_and_guards_at_tick_0() -> void:
	var w := MatchSetup.create(21)
	var enclaves := 0
	var guards := 0
	for id in w.sorted_ids():
		var e: Entity = w.get_entity(id)
		if _is_enclave(e):
			enclaves += 1
		elif e.kind == "unit" and e.owner == -1 and e.home_id != -1:
			guards += 1
	assert_eq(enclaves, 6)
	assert_eq(guards, 30)


## The scripted economy never captures an enclave, and no living guard strays past its leash.
func test_replay_guards_stay_leashed_and_enclaves_neutral() -> void:
	var w := MatchSetup.create(21)
	var sched := Replay.sample_schedule(w)
	for t in 3000:
		w.step(sched.get(t, []))
	var alive := 0
	for id in w.sorted_ids():
		var e: Entity = w.get_entity(id)
		if _is_enclave(e):
			assert_eq(e.owner, -1)
		elif e.kind == "unit" and e.owner == -1 and e.home_id != -1:
			alive += 1
			var home: Entity = w.get_entity(e.home_id)
			assert_true(home != null)
			assert_true(Fx.dist(e.pos, home.pos) <= Defs.GUARD_LEASH * Fx.SCALE)
	assert_true(alive > 0)
