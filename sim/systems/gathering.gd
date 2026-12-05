class_name Gathering
extends RefCounted

const RETARGET_RANGE := 10000  # milli-tiles


static func update(world: World) -> void:
	for id in world.sorted_ids():
		var u: Entity = world.get_entity(id)
		if u == null or u.kind != "unit" or u.order != "gather":
			continue
		match u.gather_state:
			"to_resource":
				_to_resource(world, u)
			"harvesting":
				_harvesting(world, u)
			"to_dropoff":
				_to_dropoff(world, u)


static func _to_resource(world: World, u: Entity) -> void:
	var t := _target(world, u)
	if t == null:
		_retarget(world, u)  # node vanished: retarget now, even mid-walk
		return
	if not Movement.arrived(u):
		return
	if adjacent(u, t):
		u.gather_state = "harvesting"
		u.timer = 0
	else:
		_retarget(world, u, t.id)  # unreachable (or path cut off)


static func _harvesting(world: World, u: Entity) -> void:
	var t := _target(world, u)
	if t == null:
		_retarget(world, u)
		return
	if not adjacent(u, t):
		start_to_resource(world, u, t)  # pushed out of reach: walk back
		return
	u.timer += 1
	var need := Stats.unit(world, u.owner, u.type, "gather_ticks", 1)
	if t.type == "farm":
		need = maxi(1, need * (100 + Stats.unit(world, u.owner, u.type, "farm_harvest_pct", 0)) / 100)
	if u.timer < need:
		return
	u.timer = 0
	t.amount -= 1
	u.carry += 1
	u.carry_res = u.gather_res
	var depleted := t.amount <= 0
	if depleted:
		world.remove_entity(t.id)
	if u.carry >= Stats.unit(world, u.owner, u.type, "carry", 10):
		_go_dropoff(world, u)
	elif depleted:
		_retarget(world, u)


static func _to_dropoff(world: World, u: Entity) -> void:
	if not Movement.arrived(u):
		return
	if u.carry > 0:
		if not _next_to_dropoff(world, u):
			go_idle(u)  # unreachable drop-off: keep carry
			return
		world.stock[u.owner][u.carry_res] += u.carry
		u.carry = 0
	var t := _target(world, u)
	if t != null:
		start_to_resource(world, u, t)
	else:
		_retarget(world, u)


## Unit tile within the one-tile ring around e's footprint.
static func adjacent(u: Entity, e: Entity) -> bool:
	return tile_adjacent(Fx.to_tile(u.pos), e)


## True if the unit's planned path (or its current tile when the path is empty) ends next
## to e. The pathfinder stops at the nearest reachable tile, so a path can be non-empty
## yet never get there.
static func path_reaches(u: Entity, e: Entity) -> bool:
	var end := u.path[-1] if not u.path.is_empty() else Fx.to_tile(u.pos)
	return tile_adjacent(end, e)


static func tile_adjacent(ut: Vector2i, e: Entity) -> bool:
	var f := maxi(e.footprint, 1)
	return ut.x >= e.tile.x - 1 and ut.x <= e.tile.x + f and ut.y >= e.tile.y - 1 and ut.y <= e.tile.y + f


static func _next_to_dropoff(world: World, u: Entity) -> bool:
	for id in world.sorted_ids():
		var b: Entity = world.entities[id]
		if b.owner == u.owner and world.is_dropoff_for(b, u.carry_res):
			if adjacent(u, b):
				return true
	return false


## Sends the unit toward resource t. Reachability is decided in path_ready, once the
## queued path has been computed: an unreachable t sends the unit idle (keeping carry).
static func start_gather(world: World, u: Entity, target: Entity) -> void:
	var res := res_of(target)
	u.amove_goal = Vector2i(-1, -1)
	u.order = "gather"
	u.target_id = target.id
	u.gather_res = res
	u.gather_state = "to_resource"
	u.timer = 0
	if u.carry > 0 and u.carry_res != res:
		u.carry = 0
		u.carry_res = ""
	start_to_resource(world, u, target)


static func start_to_resource(world: World, u: Entity, t: Entity) -> void:
	u.target_id = t.id
	u.gather_state = "to_resource"
	u.timer = 0
	Movement.plan_path(world, u, Pathfinder.approach_tile(world.map, t.tile, Fx.to_tile(u.pos)))


## Called by Movement.service_paths right after a gathering unit's queued path is
## computed: goes idle (keeping carry) if the path cannot end next to its destination.
static func path_ready(world: World, u: Entity) -> void:
	match u.gather_state:
		"to_resource":
			var t := _target(world, u)
			if t != null and not path_reaches(u, t):
				go_idle(u)
		"to_dropoff":
			if not _path_reaches_dropoff(world, u):
				go_idle(u)  # unreachable drop-off: keep carry


static func _path_reaches_dropoff(world: World, u: Entity) -> bool:
	for id in world.sorted_ids():
		var b: Entity = world.entities[id]
		if b.owner == u.owner and world.is_dropoff_for(b, u.carry_res):
			if path_reaches(u, b):
				return true
	return false


static func _target(world: World, u: Entity) -> Entity:
	var t := world.get_entity(u.target_id)
	if t != null and world.is_gatherable_by(t, u):
		return t
	return null


## Resource a gather target yields.
static func res_of(t: Entity) -> String:
	if t.kind == "resource":
		return Defs.RESOURCE_NODES[t.type]["res"]
	return "food"


static func _go_dropoff(world: World, u: Entity) -> void:
	var best: Entity = null
	var best_d := 0
	for id in world.sorted_ids():
		var b: Entity = world.entities[id]
		if b.owner != u.owner or not world.is_dropoff_for(b, u.carry_res):
			continue
		var d := Fx.dist(u.pos, b.pos)
		if best == null or d < best_d:
			best = b
			best_d = d
	if best == null:
		go_idle(u)
		return
	u.gather_state = "to_dropoff"
	u.timer = 0
	Movement.plan_path(world, u, Pathfinder.approach_tile(world.map, best.tile, Fx.to_tile(u.pos), best.footprint))


static func go_idle(u: Entity) -> void:
	u.order = "idle"
	u.path = []
	u.path_pending = false
	u.gather_state = ""
	u.gather_res = ""
	u.target_id = -1
	u.timer = 0


static func _retarget(world: World, u: Entity, exclude: int = -1) -> void:
	var best: Entity = null
	var best_d := 0
	for id in world.sorted_ids():
		var r: Entity = world.entities[id]
		if r.id == exclude or not world.is_gatherable_by(r, u) or res_of(r) != u.gather_res:
			continue
		var d := Fx.dist(u.pos, r.pos)
		if d > RETARGET_RANGE:
			continue
		if best == null or d < best_d:
			best = r
			best_d = d
	var cap: int = Stats.unit(world, u.owner, u.type, "carry", 10)
	if best != null:
		u.target_id = best.id
		if u.carry >= cap:
			_go_dropoff(world, u)
		else:
			start_to_resource(world, u, best)
	elif u.carry > 0:
		# no alternative: deliver once, then idle (carry is 0 on the next retarget)
		u.target_id = -1
		_go_dropoff(world, u)
	else:
		go_idle(u)
