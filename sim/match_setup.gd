class_name MatchSetup
extends RefCounted


static func create(seed: int) -> World:
	var gen := MapGenerator.generate(seed)
	var w := World.new(gen["map"], 2)
	var starts: Array = gen["starts"]
	for p in 2:
		var s: Vector2i = starts[p]
		w.spawn_building(p, "hub", s - Vector2i(1, 1))
		# Point-mirrored: player 0 spawns below its hub, player 1 above (toward the centre).
		var side := 1 if p == 0 else -1
		for i in 3:
			w.spawn_unit(p, "scavenger", s + side * Vector2i(-1 + i, 3))
	for r in gen["resources"]:
		w.spawn_resource(r["type"], r["tile"])
	return w
