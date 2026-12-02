class_name World
extends RefCounted

const TICK_RATE := 20

var tick: int = 0
var map: GameMap
var entities: Dictionary = {}  # id -> Entity
var next_id: int = 1
var stock: Array = []  # per player: {resource: amount}


func _init(p_map: GameMap, players: int) -> void:
	map = p_map
	for i in players:
		stock.append(Defs.START_STOCK.duplicate())


func _add(e: Entity) -> Entity:
	e.id = next_id
	next_id += 1
	e.prev_pos = e.pos
	entities[e.id] = e
	return e


func spawn_unit(owner: int, type: String, tile: Vector2i) -> Entity:
	var e := Entity.new()
	e.owner = owner
	e.kind = "unit"
	e.type = type
	e.tile = tile
	e.pos = Fx.tile_center(tile)
	e.hp = Defs.UNITS[type]["hp"]
	return _add(e)


func spawn_building(owner: int, type: String, top_left: Vector2i) -> Entity:
	var def: Dictionary = Defs.BUILDINGS[type]
	var size: int = def["size"]
	var e := Entity.new()
	e.owner = owner
	e.kind = "building"
	e.type = type
	e.tile = top_left
	e.footprint = size
	# centre of footprint in milli-tiles
	e.pos = Vector2i(top_left.x * Fx.SCALE + size * Fx.SCALE / 2, top_left.y * Fx.SCALE + size * Fx.SCALE / 2)
	e.hp = def["hp"]
	_set_footprint_blocked(e, true)
	return _add(e)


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


func get_entity(id: int) -> Entity:
	return entities.get(id, null)


func sorted_ids() -> Array:
	var ids := entities.keys()
	ids.sort()
	return ids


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
	for id in sorted_ids():
		var e: Entity = entities[id]
		e.prev_pos = e.pos
	for cmd in commands:
		if typeof(cmd) == TYPE_DICTIONARY:
			_apply_command(cmd)
	Movement.update(self)
	Gathering.update(self)
	tick += 1


func _apply_command(cmd: Dictionary) -> void:
	var player = cmd.get("player", -1)
	var raw_units = cmd.get("units", [])
	if typeof(player) != TYPE_INT or typeof(raw_units) != TYPE_ARRAY:
		return
	var units := owned_units(player, raw_units)
	match cmd.get("type", ""):
		"move":
			_cmd_move(cmd, units)
		"gather":
			_cmd_gather(cmd, units)
		"stop":
			_cmd_stop(cmd, units)


func _cmd_move(cmd: Dictionary, units: Array) -> void:
	var raw = cmd.get("tile", null)
	if typeof(raw) != TYPE_VECTOR2I:
		return
	var goal := Vector2i(clampi(raw.x, 0, map.size - 1), clampi(raw.y, 0, map.size - 1))
	for id in units:
		var u: Entity = entities[id]
		_clear_gather(u)
		u.order = "move"
		Movement.plan_path(self, u, goal)


func _clear_gather(u: Entity) -> void:
	u.gather_res = ""
	u.gather_state = ""
	u.target_id = -1


func _cmd_gather(cmd: Dictionary, units: Array) -> void:
	var tid = cmd.get("target", null)
	if typeof(tid) != TYPE_INT:
		return
	var target := get_entity(tid)
	if target == null or target.kind != "resource":
		return
	var res: String = Defs.RESOURCE_NODES[target.type]["res"]
	for id in units:
		var u: Entity = entities[id]
		u.order = "gather"
		u.target_id = target.id
		u.gather_res = res
		u.gather_state = "to_resource"
		u.timer = 0
		if u.carry > 0 and u.carry_res != res:
			u.carry = 0
		Movement.plan_path(self, u, Pathfinder.approach_tile(map, target.tile, Fx.to_tile(u.pos)))


func _cmd_stop(_cmd: Dictionary, units: Array) -> void:
	for id in units:
		var u: Entity = entities[id]
		u.order = "idle"
		u.path = []
		_clear_gather(u)


func state_hash() -> int:
	var parts: PackedStringArray = PackedStringArray()
	parts.append(str(tick))
	for id in sorted_ids():
		var e: Entity = entities[id]
		parts.append(
			"%d,%d,%s,%s,%d:%d,%d,%d,%s,%s,%s,%d,%d,%d,%d,%s,%d:%d" % [
				e.id, e.owner, e.kind, e.type, e.pos.x, e.pos.y, e.hp, e.amount,
				e.order, e.gather_state, e.carry_res, e.carry, e.target_id, e.path.size(),
				e.timer, e.gather_res, e.tile.x, e.tile.y,
			]
		)
	for s in stock:
		var sp: PackedStringArray = PackedStringArray()
		for r in Defs.RESOURCES:
			sp.append(str(s.get(r, 0)))
		parts.append(",".join(sp))
	return "|".join(parts).hash()
