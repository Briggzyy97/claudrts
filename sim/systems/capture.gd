class_name Capture
extends RefCounted
## Enclave capture and neutral guard respawn. Runs after Combat each tick.


static func update(world: World) -> void:
	var enclaves: Array = []
	var guards := {}  # enclave id -> live guard count
	var present := {}  # enclave id -> {player: true}
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "building" and bool(Defs.building_def(e.type).get("enclave", false)):
			enclaves.append(e)
			guards[e.id] = 0
			present[e.id] = {}
	if enclaves.is_empty():
		return
	for id in world.sorted_ids():
		var u: Entity = world.entities[id]
		if u.kind == "unit" and u.owner < 0 and guards.has(u.home_id):
			guards[u.home_id] += 1
	# Centre-to-unit bound: the diagonal corner of the capture square is ~7.1 tiles from a 3x3
	# centre, beyond the brief's (RADIUS + 3) = 6; 1.5x (RADIUS + footprint) covers it.
	var reach := (Defs.CAPTURE_RADIUS + 3) * Fx.SCALE * 3 / 2
	for en: Entity in enclaves:
		for id in world.grid.query(en.pos, reach):
			var u: Entity = world.entities.get(id, null)
			if u != null and u.kind == "unit" and u.owner >= 0 and _near(en, u.tile):
				present[en.id][u.owner] = true
	for en: Entity in enclaves:
		_capture(world, en, guards[en.id], present[en.id])
		_respawn(world, en, guards[en.id])


## Chebyshev distance from the footprint rectangle is within CAPTURE_RADIUS.
static func _near(en: Entity, t: Vector2i) -> bool:
	var dx := maxi(maxi(t.x - (en.tile.x + en.footprint - 1), en.tile.x - t.x), 0)
	var dy := maxi(maxi(t.y - (en.tile.y + en.footprint - 1), en.tile.y - t.y), 0)
	return maxi(dx, dy) <= Defs.CAPTURE_RADIUS


static func _decay(en: Entity, by: int) -> void:
	en.capture_progress = maxi(0, en.capture_progress - by)
	if en.capture_progress == 0:
		en.capture_player = -1


static func _capture(world: World, en: Entity, guards: int, present: Dictionary) -> void:
	if en.owner >= 0 and present.has(en.owner):
		_decay(en, 2)  # defended
		return
	if guards > 0:
		return
	var others: Array = present.keys()
	others.sort()
	if others.is_empty():
		_decay(en, 1)
		return
	if others.size() > 1:
		return  # contested: paused
	var p: int = others[0]
	if en.capture_player == -1 or en.capture_player == p:
		en.capture_player = p
		en.capture_progress += 1
		if en.capture_progress >= Defs.CAPTURE_TICKS:
			_flip(world, en, p)
	else:
		_decay(en, 2)


static func _flip(world: World, en: Entity, p: int) -> void:
	en.owner = p
	en.capture_progress = 0
	en.capture_player = -1
	en.queue = []  # paid research/training is lost, no refund
	en.train_timer = 0
	en.held_timer = 0
	en.rally = Vector2i(-1, -1)
	Traits.on_ownership_changed(world, en)


static func _respawn(world: World, en: Entity, guards: int) -> void:
	if en.owner >= 0 or guards >= Defs.GUARD_MAX:
		en.guard_timer = 0
		return
	en.guard_timer += 1
	if en.guard_timer < Defs.GUARD_RESPAWN_TICKS:
		return
	var tile := _free_ring_tile(world, en)
	if tile.x < 0:
		return  # hold until a ring tile frees up
	var type := "warden" if en.guard_spawns % 2 == 0 else "sentinel"
	var g := world.spawn_unit(-1, type, tile)
	world.make_guard(g, en)
	en.guard_spawns += 1
	en.guard_timer = 0


## First passable ring tile (ascending y, x) with no unit on it.
static func _free_ring_tile(world: World, en: Entity) -> Vector2i:
	var f := en.footprint
	var occupied := {}
	for id in world.sorted_ids():
		var u: Entity = world.entities[id]
		if u.kind == "unit":
			occupied[u.tile] = true
	for y in range(en.tile.y - 1, en.tile.y + f + 1):
		for x in range(en.tile.x - 1, en.tile.x + f + 1):
			if x != en.tile.x - 1 and x != en.tile.x + f and y != en.tile.y - 1 and y != en.tile.y + f:
				continue
			var c := Vector2i(x, y)
			if not world.map.is_passable(c):
				continue
			if not occupied.has(c):
				return c
	return Vector2i(-1, -1)
