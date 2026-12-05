class_name Production
extends RefCounted
## Unit training: queue heads tick up while population allows, then spawn at the building.


static func update(world: World) -> void:
	for id in world.sorted_ids():
		var b: Entity = world.get_entity(id)
		if b == null or b.kind != "building" or not b.complete or b.queue.is_empty():
			continue
		_drop_suspended(world, b)
		if b.queue.is_empty():
			continue
		if Defs.RESEARCH.has(b.queue[0]):
			_research(world, b)
			continue
		var udef: Dictionary = Defs.unit_def(b.queue[0])
		if udef.is_empty():
			b.queue.remove_at(0)
			b.train_timer = 0
			continue
		var total: int = udef["train_ticks"]
		if Economy.pop_used(world, b.owner) >= Economy.pop_cap(world, b.owner):
			# Research never waits behind a pop-blocked unit: the first research jumps to
			# the head and the unit's progress is parked in held_timer until it finishes.
			var ri := _first_research_index(b)
			if ri > 0:
				var rid: String = b.queue[ri]
				b.queue.remove_at(ri)
				b.queue.insert(0, rid)
				b.held_timer = b.train_timer
				b.train_timer = 0
				_research(world, b)
				continue
			if b.train_timer == 0:
				continue
		# Population is checked every tick: training pauses mid-way while the player is at
		# the cap, and a finished unit held at train_ticks (no free ring tile) also waits
		# here, so it never spawns over the cap when the ring opens.
		if Economy.pop_used(world, b.owner) >= Economy.pop_cap(world, b.owner):
			continue
		if b.train_timer < total:
			b.train_timer += 1
		if b.train_timer >= total:
			_spawn(world, b)


## Queued units whose trait the owner no longer has active are removed and refunded.
static func _drop_suspended(world: World, b: Entity) -> void:
	var req: String = Defs.building_def(b.type).get("trains_require", "")
	if req == "" or world.has_research(b.owner, req):
		return
	var kept: Array[String] = []
	for i in b.queue.size():
		var item: String = b.queue[i]
		if Defs.unit_def(item).is_empty():
			kept.append(item)
			continue
		Economy.refund(world, b.owner, Defs.unit_def(item)["cost"])
		if i == 0:
			b.train_timer = 0
	b.queue = kept
	if not kept.any(func(q): return not Defs.unit_def(q).is_empty()):
		b.held_timer = 0


static func _first_research_index(b: Entity) -> int:
	for i in b.queue.size():
		if Defs.RESEARCH.has(b.queue[i]):
			return i
	return -1


## A research head needs no population; on completion it is recorded for the owner.
static func _research(world: World, b: Entity) -> void:
	var id: String = b.queue[0]
	b.train_timer += 1
	if b.train_timer >= int(Defs.RESEARCH[id]["ticks"]):
		if b.owner >= 0 and b.owner < world.researched.size():
			if Defs.RESEARCH[id].has("trait"):
				world.trait_paid[b.owner][id] = true
				Traits.recompute(world)
			else:
				world.grant_research(b.owner, id)
		b.queue.remove_at(0)
		b.train_timer = 0
		if not b.queue.is_empty() and not Defs.RESEARCH.has(b.queue[0]):
			b.train_timer = b.held_timer  # the parked unit resumes where it stopped
		b.held_timer = 0


static func _spawn(world: World, b: Entity) -> void:
	var map := world.map
	var target := b.rally
	if target.x < 0:
		target = b.tile + Vector2i(b.footprint / 2, b.footprint)
	var tile := Pathfinder.ring_tile(map, b.tile, target, b.footprint)
	if tile.x < 0:
		return  # no free ring tile: hold at train_ticks and retry
	var u := world.spawn_unit(b.owner, b.queue[0], tile)
	b.queue.remove_at(0)
	b.train_timer = 0
	b.held_timer = 0
	if b.rally.x >= 0 and b.rally != tile:
		u.order = "move"
		Movement.plan_path(world, u, b.rally)
