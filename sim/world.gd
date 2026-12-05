class_name World
extends RefCounted

const TICK_RATE := 20

var tick: int = 0
var map: GameMap
var entities: Dictionary = {}  # id -> Entity
var next_id: int = 1
var stock: Array = []  # per player: {resource: amount}
var grid := SpatialGrid.new()
var path_queue: Array = []  # FIFO of unit ids awaiting path computation
# Per player: PackedByteArray(size*size). visible is recomputed by Visibility; explored is sticky.
var visible: Array = []
var explored: Array = []
var vis_version: int = 0
var winner: int = -1  # -1 = none yet (or a draw)
var defeated: Array[bool] = []
# Per player: ids -> true of completed research. Trait research is revoked while its enclave is lost.
var researched: Array = []
# Per player: trait research id -> true once paid for (stays when the trait is suspended).
var trait_paid: Array = []
# Per player: first tick at which the Rail Clan transfer may be used again.
var rail_ready_at: Array = []
# Per-player cache of effect dicts in sorted-research-id order; rebuilt when the
# player's research version changes (grant/revoke).
var _fx_cache: Array = []
var _fx_version: Array = []  # per player; bumped on every grant/revoke
var _fx_built: Array = []  # version each cache entry was built at
var _fx_cache_none: Array = []
var _disc_cache: Dictionary = {}  # radius -> Array[Vector2i] offsets
# Ascending entity ids. Replaced (never mutated in place) on add/remove, so a snapshot
# returned by sorted_ids() stays valid while entities spawn or die during iteration.
var _ids: Array = []


func _init(p_map: GameMap, players: int) -> void:
	map = p_map
	for i in players:
		stock.append(Defs.START_STOCK.duplicate())
		defeated.append(false)
		researched.append({})
		trait_paid.append({})
		rail_ready_at.append(0)
		_fx_cache.append([])
		_fx_version.append(0)
		_fx_built.append(-1)
		var ex := PackedByteArray()
		ex.resize(map.size * map.size)
		explored.append(ex)
		visible.append(ex.duplicate())


func has_research(player: int, id: String) -> bool:
	if player < 0 or player >= researched.size():
		return false
	return researched[player].has(id)


## Record a completed research. No-op for an invalid player or research id.
func grant_research(player: int, id: String) -> void:
	if player < 0 or player >= researched.size() or not Defs.RESEARCH.has(id):
		return
	researched[player][id] = true
	_fx_version[player] += 1


## Remove a research (and its effects). No-op for an invalid player or id.
func revoke_research(player: int, id: String) -> void:
	if player < 0 or player >= researched.size() or not Defs.RESEARCH.has(id):
		return
	researched[player].erase(id)
	_fx_version[player] += 1


## Effects of the player's completed research, ordered by research id. Shared: do not mutate.
func research_effects(player: int) -> Array:
	if player < 0 or player >= researched.size():
		return _fx_cache_none
	var done: Dictionary = researched[player]
	if _fx_built[player] != _fx_version[player]:
		var ids: Array = done.keys()
		ids.sort()
		var out: Array = []
		for rid in ids:
			out.append_array(Defs.RESEARCH.get(rid, {}).get("effects", []))
		_fx_cache[player] = out
		_fx_built[player] = _fx_version[player]
	return _fx_cache[player]


func is_explored(player: int, t: Vector2i) -> bool:
	if player < 0 or player >= explored.size() or not map.in_bounds(t):
		return false
	return explored[player][t.y * map.size + t.x] == 1


func is_visible(player: int, t: Vector2i) -> bool:
	if player < 0 or player >= visible.size() or not map.in_bounds(t):
		return false
	return visible[player][t.y * map.size + t.x] == 1


## Offsets (dx, dy) with dx*dx + dy*dy <= r*r, cached per radius.
func disc_offsets(r: int) -> Array:
	if not _disc_cache.has(r):
		var out: Array = []
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dx * dx + dy * dy <= r * r:
					out.append(Vector2i(dx, dy))
		_disc_cache[r] = out
	return _disc_cache[r]


## Whether player may place a building of type with its footprint at top_left.
func can_place(player: int, type: String, top_left: Vector2i) -> bool:
	var def: Dictionary = Defs.building_def(type)
	if def.is_empty():
		return false
	var size: int = def["size"]
	for dy in size:
		for dx in size:
			var t := top_left + Vector2i(dx, dy)
			if not map.is_passable(t) or not is_explored(player, t):
				return false
	for id in _ids:
		var e: Entity = entities[id]
		if e.kind != "unit":
			continue
		var d := e.tile - top_left
		if d.x >= 0 and d.y >= 0 and d.x < size and d.y < size:
			return false
	return true


## The player's own building with this id, else null (non-int ids included).
func owned_building(player: int, id) -> Entity:
	if typeof(id) != TYPE_INT:
		return null
	var e := get_entity(id)
	if e == null or e.kind != "building" or e.owner != player:
		return null
	return e


func _add(e: Entity) -> Entity:
	e.id = next_id
	next_id += 1
	e.prev_pos = e.pos
	entities[e.id] = e
	var ids := _ids.duplicate()
	ids.append(e.id)  # ids only grow, so appending keeps the order
	_ids = ids
	return e


func spawn_unit(owner: int, type: String, tile: Vector2i) -> Entity:
	var e := Entity.new()
	e.owner = owner
	e.kind = "unit"
	e.type = type
	e.tile = tile
	e.pos = Fx.tile_center(tile)
	e.hp = int(Defs.unit_def(type).get("hp", 1))
	e.max_hp = e.hp
	return _add(e)


## Makes a neutral unit a guard of `home`: it returns to its current tile after fights.
func make_guard(unit: Entity, home: Entity) -> void:
	unit.home_id = home.id
	unit.home_tile = unit.tile


func spawn_building(owner: int, type: String, top_left: Vector2i, complete: bool = true) -> Entity:
	var def: Dictionary = Defs.building_def(type)
	var size: int = def["size"]
	var e := Entity.new()
	e.owner = owner
	e.kind = "building"
	e.type = type
	e.tile = top_left
	e.footprint = size
	# centre of footprint in milli-tiles
	e.pos = Vector2i(top_left.x * Fx.SCALE + size * Fx.SCALE / 2, top_left.y * Fx.SCALE + size * Fx.SCALE / 2)
	e.max_hp = int(def["hp"])
	e.complete = complete
	if complete:
		e.hp = e.max_hp
		e.amount = Stats.building(self, owner, type, "food")
	else:
		e.hp = 1
	_set_footprint_blocked(e, true)
	return _add(e)


## Owned, complete building that accepts res.
func is_dropoff_for(b: Entity, res: String) -> bool:
	if b.kind != "building" or not b.complete:
		return false
	var def := Defs.building_def(b.type)
	if bool(def.get("enclave", false)) and b.owner < 0:
		return false
	return Defs.stat(def, "dropoff", []).has(res)


## Resource node, or a complete farm owned by the unit's owner.
func is_gatherable_by(t: Entity, u: Entity) -> bool:
	if t.kind == "resource":
		return true
	return t.kind == "building" and t.type == "farm" and t.complete and t.owner == u.owner


func spawn_resource(type: String, tile: Vector2i) -> Entity:
	var def: Dictionary = Defs.RESOURCE_NODES[type]
	var e := Entity.new()
	e.owner = -1
	e.kind = "resource"
	e.type = type
	e.tile = tile
	e.pos = Fx.tile_center(tile)
	e.amount = def["amount"]
	_set_footprint_blocked(e, true)
	return _add(e)


func _set_footprint_blocked(e: Entity, b: bool) -> void:
	for dy in e.footprint:
		for dx in e.footprint:
			var t := e.tile + Vector2i(dx, dy)
			if map.in_bounds(t):
				map.set_blocked(t, b)


func remove_entity(id: int) -> void:
	var e := get_entity(id)
	if e == null:
		return
	if e.kind != "unit":
		_set_footprint_blocked(e, false)
	entities.erase(id)
	var ids := _ids.duplicate()
	ids.erase(id)
	_ids = ids


func get_entity(id: int) -> Entity:
	return entities.get(id, null)


## Entity ids in ascending order. The returned array is shared: do not mutate it.
func sorted_ids() -> Array:
	return _ids


func owned_units(player: int, ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		if typeof(id) != TYPE_INT or out.has(id):
			continue
		var e := get_entity(id)
		if e != null and e.kind == "unit" and e.owner == player:
			out.append(id)
	return out


func step(commands: Array) -> void:
	if tick == 0:
		Visibility.update(self)
	for id in sorted_ids():
		var e: Entity = entities[id]
		e.prev_pos = e.pos
	for cmd in commands:
		if typeof(cmd) == TYPE_DICTIONARY:
			_apply_command(cmd)
	Movement.service_paths(self)
	Movement.update(self)
	Separation.update(self)
	grid.rebuild(self)
	Construction.update(self)
	Production.update(self)
	Gathering.update(self)
	Combat.update(self)
	Capture.update(self)
	if tick % Defs.VIS_INTERVAL == 0:
		Visibility.update(self)
	_check_victory()
	tick += 1


## True when every player has been defeated (they all fell in the same tick, so nobody won).
func is_draw() -> bool:
	if defeated.is_empty():
		return false
	for d in defeated:
		if not d:
			return false
	return true


## A player with no buildings (foundations count) is defeated for good. Exactly one
## survivor wins; if everyone falls in the same tick it is a draw (winner stays -1); once set, winner never changes.
func _check_victory() -> void:
	var has_building: Array[bool] = []
	has_building.resize(stock.size())
	for id in _ids:
		var e: Entity = entities[id]
		if e.kind == "building" and e.owner >= 0 and e.owner < has_building.size() \
				and not bool(Defs.building_def(e.type).get("enclave", false)):
			has_building[e.owner] = true
	var alive := 0
	var last := -1
	for p in stock.size():
		if not has_building[p]:
			defeated[p] = true
		if not defeated[p]:
			alive += 1
			last = p
	if winner == -1 and alive == 1:
		winner = last


func _apply_command(cmd: Dictionary) -> void:
	var player = cmd.get("player", -1)
	if typeof(player) != TYPE_INT or player < 0 or player >= stock.size():
		return
	match cmd.get("type", ""):
		"train":
			_cmd_train(player, cmd)
			return
		"cancel":
			_cmd_cancel(player, cmd)
			return
		"rally":
			_cmd_rally(player, cmd)
			return
		"research":
			_cmd_research(player, cmd)
			return
		"rail":
			var raw_rail = cmd.get("units", [])
			if typeof(raw_rail) == TYPE_ARRAY:
				_cmd_rail(player, cmd, owned_units(player, raw_rail))
			return
	var raw_units = cmd.get("units", [])
	if typeof(raw_units) != TYPE_ARRAY:
		return
	var units := owned_units(player, raw_units)
	match cmd.get("type", ""):
		"build":
			_cmd_build(player, cmd, _builders(units))
		"assist":
			_cmd_assist(player, cmd, _builders(units))
		"move":
			_cmd_move(cmd, units)
		"attack_move":
			_cmd_move(cmd, units, true)
		"gather":
			_cmd_gather(cmd, _builders(units))
		"stop":
			_cmd_stop(cmd, units)
		"attack":
			_cmd_attack(player, cmd, units)


func _cmd_train(player: int, cmd: Dictionary) -> void:
	var b := owned_building(player, cmd.get("building", null))
	var type = cmd.get("unit", null)
	if b == null or not b.complete or typeof(type) != TYPE_STRING:
		return
	if not Defs.building_def(b.type).get("trains", []).has(type) or b.queue.size() >= Defs.QUEUE_MAX:
		return
	var req: String = Defs.building_def(b.type).get("trains_require", "")
	if req != "" and not has_research(player, req):
		return  # trait inactive: reject without charging
	if Economy.pay(self, player, Defs.unit_def(type)["cost"]):
		b.queue.append(type)


func _cmd_research(player: int, cmd: Dictionary) -> void:
	var b := owned_building(player, cmd.get("building", null))
	var id = cmd.get("research", null)
	if b == null or not b.complete or typeof(id) != TYPE_STRING or not Defs.RESEARCH.has(id):
		return
	if not Defs.building_def(b.type).get("researches", []).has(id) or b.queue.size() >= Defs.QUEUE_MAX:
		return
	if has_research(player, id) or _research_queued(player, id):
		return
	var def: Dictionary = Defs.RESEARCH[id]
	if def.has("trait") and trait_paid[player].has(id):
		return  # already paid for, even if currently suspended
	for req: String in def["requires"]:
		if not has_research(player, req):
			return
	if Economy.pay(self, player, def["cost"]):
		b.queue.append(id)


## Is this research already in the queue of any of the player's buildings?
func _research_queued(player: int, id: String) -> bool:
	for eid in sorted_ids():
		var e := get_entity(eid)
		if e.kind == "building" and e.owner == player and e.queue.has(id):
			return true
	return false


func _cmd_cancel(player: int, cmd: Dictionary) -> void:
	var b := owned_building(player, cmd.get("building", null))
	if b == null or b.queue.is_empty():
		return
	var type: String = b.queue.pop_back()
	var cost: Dictionary = Defs.RESEARCH[type]["cost"] if Defs.RESEARCH.has(type) else Defs.unit_def(type).get("cost", {})
	Economy.refund(self, player, cost)
	if b.queue.is_empty():
		b.train_timer = 0
	if not b.queue.any(func(q): return Defs.unit_def(q).size() > 0):
		b.held_timer = 0  # the parked unit was cancelled


func _cmd_rally(player: int, cmd: Dictionary) -> void:
	var b := owned_building(player, cmd.get("building", null))
	var raw = cmd.get("tile", null)
	if b == null or typeof(raw) != TYPE_VECTOR2I:
		return
	if Defs.building_def(b.type).get("trains", []).is_empty():
		return
	b.rally = Vector2i(clampi(raw.x, 0, map.size - 1), clampi(raw.y, 0, map.size - 1))


## Rail Clan transfer: own units near another own station jump to free ring tiles of `station`.
func _cmd_rail(player: int, cmd: Dictionary, units: Array) -> void:
	if not has_research(player, "trait_rail_clan") or tick < rail_ready_at[player]:
		return
	var dest := owned_building(player, cmd.get("station", null))
	if dest == null or not _is_rail_station(dest):
		return
	var stations: Array = []
	for id in sorted_ids():
		var b: Entity = entities[id]
		if b.id != dest.id and b.kind == "building" and b.owner == player and _is_rail_station(b):
			stations.append(b)
	units.sort()
	var boarding: Array = []
	for id in units:
		var u: Entity = entities[id]
		for st in stations:
			if _chebyshev_to_footprint(u.tile, st) <= Defs.RAIL_RANGE:
				boarding.append(id)
				break
		if boarding.size() >= Defs.RAIL_MAX_UNITS:
			break
	if boarding.is_empty():
		return
	var free := _free_ring_tiles(dest)
	var moved := 0
	for id in boarding:
		if moved >= free.size():
			break
		var u: Entity = entities[id]
		var t: Vector2i = free[moved]
		moved += 1
		Gathering.go_idle(u)
		u.amove_goal = Vector2i(-1, -1)
		u.pos = Fx.tile_center(t)
		u.prev_pos = u.pos
		u.tile = t
	if moved > 0:
		rail_ready_at[player] = tick + Defs.RAIL_COOLDOWN


func _is_rail_station(b: Entity) -> bool:
	if b.kind != "building" or not b.complete:
		return false
	return b.type == "hub" or bool(Defs.building_def(b.type).get("enclave", false))


func _chebyshev_to_footprint(t: Vector2i, b: Entity) -> int:
	var dx := maxi(maxi(b.tile.x - t.x, t.x - (b.tile.x + b.footprint - 1)), 0)
	var dy := maxi(maxi(b.tile.y - t.y, t.y - (b.tile.y + b.footprint - 1)), 0)
	return maxi(dx, dy)


## Passable, unit-free tiles of the one-tile ring around a building, ordered y then x.
func _free_ring_tiles(b: Entity) -> Array:
	var occupied := {}
	for id in sorted_ids():
		var e: Entity = entities[id]
		if e.kind == "unit":
			occupied[e.tile] = true
	var out: Array = []
	var x0 := b.tile.x - 1
	var y0 := b.tile.y - 1
	var x1 := b.tile.x + b.footprint
	var y1 := b.tile.y + b.footprint
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if x != x0 and x != x1 and y != y0 and y != y1:
				continue
			var c := Vector2i(x, y)
			if map.in_bounds(c) and map.is_passable(c) and not occupied.has(c):
				out.append(c)
	return out


func _cmd_move(cmd: Dictionary, units: Array, attack_move: bool = false) -> void:
	var raw = cmd.get("tile", null)
	if typeof(raw) != TYPE_VECTOR2I:
		return
	var goal := Vector2i(clampi(raw.x, 0, map.size - 1), clampi(raw.y, 0, map.size - 1))
	var goals: Array[Vector2i] = []
	if units.size() > 1:
		goals = Formation.spread(map, goal, units.size())
	units.sort()
	for i in units.size():
		var u: Entity = entities[units[i]]
		_clear_gather(u)
		u.order = "move"
		var g := goal
		if not goals.is_empty():
			g = goals[mini(i, goals.size() - 1)]
		if attack_move and Combat.is_military(u):
			u.amove_goal = g
		Movement.plan_path(self, u, g)


func _clear_gather(u: Entity) -> void:
	u.amove_goal = Vector2i(-1, -1)
	u.gather_res = ""
	u.gather_state = ""
	u.target_id = -1


func _cmd_gather(cmd: Dictionary, units: Array) -> void:
	var tid = cmd.get("target", null)
	if typeof(tid) != TYPE_INT:
		return
	var target := get_entity(tid)
	if target == null or (target.kind != "resource" and target.type != "farm"):
		return
	for id in units:
		var u: Entity = entities[id]
		if is_gatherable_by(target, u):
			Gathering.start_gather(self, u, target)


## Units whose def has builder: true.
func _builders(units: Array) -> Array:
	return units.filter(func(id): return Defs.unit_def(entities[id].type).get("builder", false))


func _cmd_build(player: int, cmd: Dictionary, builders: Array) -> void:
	var type = cmd.get("building", null)
	var tile = cmd.get("tile", null)
	if typeof(type) != TYPE_STRING or not Defs.BUILDINGS.has(type) or typeof(tile) != TYPE_VECTOR2I:
		return
	if builders.is_empty() or not can_place(player, type, tile):
		return
	if not Economy.pay(self, player, Defs.building_def(type)["cost"]):
		return
	var f := spawn_building(player, type, tile, false)
	_assign_builders(builders, f)


func _cmd_assist(player: int, cmd: Dictionary, builders: Array) -> void:
	var f := owned_building(player, cmd.get("target", null))
	if f == null or f.complete:
		return
	_assign_builders(builders, f)


func _assign_builders(builders: Array, f: Entity) -> void:
	for id in builders:
		var u: Entity = entities[id]
		_clear_gather(u)
		u.order = "build"
		u.target_id = f.id
		Movement.plan_path(self, u, Pathfinder.approach_tile(map, f.tile, Fx.to_tile(u.pos), f.footprint))


func _cmd_attack(player: int, cmd: Dictionary, units: Array) -> void:
	var tid = cmd.get("target", null)
	if typeof(tid) != TYPE_INT:
		return
	var target := get_entity(tid)
	if not Combat.hostile(player, target):
		return
	for id in units:
		var u: Entity = entities[id]
		_clear_gather(u)
		u.timer = 0
		u.path = []
		u.path_pending = false
		u.order = "attack"
		u.target_id = tid
		u.repath_at = 0
		u.chase_tile = Vector2i(-1, -1)
		u.auto_target = false


## Applies already-armor-reduced damage; removes the target at hp <= 0.
func damage(target: Entity, amount: int, attacker_id: int) -> void:
	if target.kind == "building" and bool(Defs.building_def(target.type).get("invulnerable", false)):
		return
	target.hp -= amount
	target.last_attacker = attacker_id
	if target.hp <= 0:
		kill(target)


## Immediate death: buildings unblock their tiles, a unit's carry is lost with it.
func kill(e: Entity) -> void:
	remove_entity(e.id)


func _cmd_stop(_cmd: Dictionary, units: Array) -> void:
	for id in units:
		var u: Entity = entities[id]
		u.order = "idle"
		u.path = []
		u.path_pending = false
		_clear_gather(u)


func state_hash() -> int:
	var parts: PackedStringArray = PackedStringArray()
	parts.append(str(tick))
	parts.append(str(next_id))
	parts.append(str(hash(map.blocked)))
	parts.append("%d:%s" % [winner, ",".join(defeated.map(func(d): return "1" if d else "0"))])
	for id in sorted_ids():
		var e: Entity = entities[id]
		parts.append(
			"%d,%d,%s,%s,%d:%d,%d,%d,%s,%s,%s,%d,%d,%d,%d,%s,%d:%d,%d,%d,%d,%s,%d,%d:%d,%d,%d,%d,%d:%d,%d,%d,%d,%d,%d:%d,%d,%d,%d,%d" % [
				e.id, e.owner, e.kind, e.type, e.pos.x, e.pos.y, e.hp, e.amount,
				e.order, e.gather_state, e.carry_res, e.carry, e.target_id, e.path.size(),
				e.timer, e.gather_res, e.tile.x, e.tile.y, 1 if e.path_pending else 0,
				1 if e.complete else 0, e.progress, ",".join(e.queue), e.train_timer,
				e.rally.x, e.rally.y, e.cooldown, e.last_attacker, e.repath_at,
				e.chase_tile.x, e.chase_tile.y, e.ignore_id, e.ignore_until, 1 if e.auto_target else 0,
				e.home_id, e.home_tile.x, e.home_tile.y,
				e.capture_player, e.capture_progress, e.guard_timer, e.guard_spawns,
			]
		)
		if e.held_timer != 0:  # omitted unless a unit is parked behind a research
			parts[parts.size() - 1] += ",h%d" % e.held_timer
		if e.amove_goal.x >= 0:  # omitted unless attack-moving
			parts[parts.size() - 1] += ",am%d:%d" % [e.amove_goal.x, e.amove_goal.y]
	for p in researched.size():
		var ids: Array = researched[p].keys()
		ids.sort()
		parts.append("r%d:%s" % [p, ",".join(ids)])
	for p in trait_paid.size():
		var tids: Array = trait_paid[p].keys()
		tids.sort()
		parts.append("t%d:%s" % [p, ",".join(tids)])
	if rail_ready_at.any(func(v): return v != 0):  # omitted until a rail was used
		parts.append("rail:" + ",".join(rail_ready_at.map(func(v): return str(v))))
	for s in stock:
		var sp: PackedStringArray = PackedStringArray()
		for r in Defs.RESOURCES:
			sp.append(str(s.get(r, 0)))
		parts.append(",".join(sp))
	return "|".join(parts).hash()
