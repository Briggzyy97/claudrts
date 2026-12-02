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
	if not u.path.is_empty():
		return
	if _target(world, u) != null:
		u.gather_state = "harvesting"
		u.timer = 0
	else:
		_retarget(world, u)


static func _harvesting(world: World, u: Entity) -> void:
	var t := _target(world, u)
	if t == null:
		_retarget(world, u)
		return
	var def: Dictionary = Defs.UNITS[u.type]
	u.timer += 1
	if u.timer < int(def["gather_ticks"]):
		return
	u.timer = 0
	t.amount -= 1
	u.carry += 1
	u.carry_res = u.gather_res
	var depleted := t.amount <= 0
	if depleted:
		world.remove_entity(t.id)
	if u.carry >= int(def["carry"]):
		_go_dropoff(world, u)
	elif depleted:
		_retarget(world, u)


static func _to_dropoff(world: World, u: Entity) -> void:
	if not u.path.is_empty():
		return
	if u.carry > 0:
		world.stock[u.owner][u.carry_res] += u.carry
		u.carry = 0
	if _target(world, u) != null:
		u.gather_state = "to_resource"
		u.timer = 0
		var t := _target(world, u)
		Movement.plan_path(world, u, Pathfinder.approach_tile(world.map, t.tile, Fx.to_tile(u.pos)))
	else:
		_retarget(world, u)


static func _target(world: World, u: Entity) -> Entity:
	var t := world.get_entity(u.target_id)
	if t != null and t.kind == "resource":
		return t
	return null


static func _go_dropoff(world: World, u: Entity) -> void:
	var best: Entity = null
	var best_d := 0
	for id in world.sorted_ids():
		var b: Entity = world.entities[id]
		if b.kind != "building" or b.owner != u.owner:
			continue
		if not Defs.BUILDINGS[b.type].get("dropoff", false):
			continue
		var d := Fx.dist(u.pos, b.pos)
		if best == null or d < best_d:
			best = b
			best_d = d
	if best == null:
		_go_idle(u)
		return
	u.gather_state = "to_dropoff"
	u.timer = 0
	Movement.plan_path(world, u, Pathfinder.approach_tile(world.map, best.tile, Fx.to_tile(u.pos), best.footprint))


static func _go_idle(u: Entity) -> void:
	u.order = "idle"
	u.path = []
	u.gather_state = ""
	u.gather_res = ""
	u.target_id = -1
	u.timer = 0


static func _retarget(world: World, u: Entity) -> void:
	var best: Entity = null
	var best_d := 0
	for id in world.sorted_ids():
		var r: Entity = world.entities[id]
		if r.kind != "resource" or Defs.RESOURCE_NODES[r.type]["res"] != u.gather_res:
			continue
		var d := Fx.dist(u.pos, Fx.tile_center(r.tile))
		if d > RETARGET_RANGE:
			continue
		if best == null or d < best_d:
			best = r
			best_d = d
	var cap: int = Defs.UNITS[u.type]["carry"]
	if best != null:
		u.target_id = best.id
		if u.carry >= cap:
			_go_dropoff(world, u)
		else:
			u.gather_state = "to_resource"
			u.timer = 0
			Movement.plan_path(world, u, Pathfinder.approach_tile(world.map, best.tile, Fx.to_tile(u.pos)))
	elif u.carry > 0 and u.gather_state != "to_dropoff":
		u.target_id = -1
		_go_dropoff(world, u)
	elif u.carry > 0:
		u.target_id = -1
	else:
		_go_idle(u)
