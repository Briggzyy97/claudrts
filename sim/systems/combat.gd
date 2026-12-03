class_name Combat
extends RefCounted

## Minimum ticks between chase re-plans for one attacker walking after a moving unit.
const REPATH_INTERVAL := 10
## A unit target must have moved more than this many tiles (Chebyshev) from the chase goal
## before a walking attacker re-plans.
const REPATH_DRIFT := 2
## Ticks a military unit ignores a target it found unreachable.
const IGNORE_TICKS := 100
const ACQUIRE_STAGGER := 5


## Distance (milli-tiles) from unit u to target t: centre distance for units, distance to the
## footprint rectangle for buildings (0 inside).
static func dist_to(u: Entity, t: Entity) -> int:
	if t.kind != "building":
		return Fx.dist(u.pos, t.pos)
	var x0 := t.tile.x * Fx.SCALE
	var y0 := t.tile.y * Fx.SCALE
	var x1 := x0 + t.footprint * Fx.SCALE
	var y1 := y0 + t.footprint * Fx.SCALE
	var dx := maxi(maxi(x0 - u.pos.x, u.pos.x - x1), 0)
	var dy := maxi(maxi(y0 - u.pos.y, u.pos.y - y1), 0)
	return Fx.isqrt(dx * dx + dy * dy)


static func update(world: World) -> void:
	for id in world.sorted_ids():
		var e: Entity = world.get_entity(id)  # may have died earlier this tick
		if e == null:
			continue
		if e.kind == "unit":
			e.cooldown = maxi(0, e.cooldown - 1)
			if e.order == "attack":
				_update_attacker(world, e)
			elif e.order == "idle" and _is_military(e):
				_update_idle_military(world, e)
		elif e.kind == "building":
			e.cooldown = maxi(0, e.cooldown - 1)
			if e.complete and Defs.stat(Defs.building_def(e.type), "attack", 0) > 0:
				_update_tower(world, e)


static func valid_target(u: Entity, t: Entity) -> bool:
	return t != null and t.owner >= 0 and t.owner != u.owner


static func _update_attacker(world: World, u: Entity) -> void:
	var t := world.get_entity(u.target_id)
	if not valid_target(u, t):
		_target_lost(world, u)
		return
	var def: Dictionary = Defs.unit_def(u.type)
	if dist_to(u, t) <= int(def["range"]):
		u.path = []
		u.path_pending = false
		if u.cooldown == 0:
			_hit(world, u, t, def)
		return
	var def_sight := int(def.get("sight", 0)) * Fx.SCALE * 3 / 2
	if _is_military(u) and u.auto_target and dist_to(u, t) > def_sight:
		_give_up(world, u, t, false)
		return
	if Movement.arrived(u):
		# Arrived (or nothing to walk) and still out of range: a chase that got us no
		# closer cannot succeed, so stop re-planning every tick.
		if u.tile == u.chase_tile:
			_give_up(world, u, t, true)
			return
		_chase(world, u, t)
	elif t.kind == "unit" and world.tick >= u.repath_at and _cheb(t.tile, u.path_goal) > REPATH_DRIFT:
		# Buildings never move: a walking attacker keeps its path until it arrives.
		_chase(world, u, t)


static func _cheb(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


static func _is_military(u: Entity) -> bool:
	return u.kind == "unit" and bool(Defs.unit_def(u.type).get("military", false))


## Chase abandoned: idle; military units skip this target for a while when it is unreachable.
static func _give_up(world: World, u: Entity, t: Entity, unreachable: bool) -> void:
	if unreachable and _is_military(u):
		u.ignore_id = t.id
		u.ignore_until = world.tick + IGNORE_TICKS
	Gathering.go_idle(u)


static func _hit(world: World, u: Entity, t: Entity, def: Dictionary) -> void:
	var armor: int = int(Defs.stat(Defs.unit_def(t.type) if t.kind == "unit" else Defs.building_def(t.type), "armor", 0))
	world.damage(t, maxi(1, int(def["attack"]) - armor), u.id)
	u.cooldown = int(def["cooldown"])


static func _chase(world: World, u: Entity, t: Entity) -> void:
	var goal := t.tile
	if t.kind == "building":
		goal = Pathfinder.approach_tile(world.map, t.tile, Fx.to_tile(u.pos), t.footprint)
	Movement.replan_path(world, u, goal)  # keeps walking the old path while queued
	u.repath_at = world.tick + REPATH_INTERVAL
	u.chase_tile = u.tile


## Target is gone or no longer an enemy. Military units re-acquire immediately.
static func _target_lost(world: World, u: Entity) -> void:
	Gathering.go_idle(u)
	if _is_military(u):
		_try_acquire(world, u)


static func _update_idle_military(world: World, u: Entity) -> void:
	var a := world.get_entity(u.last_attacker)
	u.last_attacker = -1
	if a != null and a.kind == "unit" and valid_target(u, a) and not (a.id == u.ignore_id and world.tick < u.ignore_until):
		_start_attack(u, a.id)
		return
	if (u.id + world.tick) % ACQUIRE_STAGGER == 0:
		_try_acquire(world, u)


static func _start_attack(u: Entity, tid: int) -> void:
	u.order = "attack"
	u.target_id = tid
	u.path = []
	u.path_pending = false
	u.repath_at = 0
	u.chase_tile = Vector2i(-1, -1)
	u.auto_target = true


## Nearest enemy unit within sight, else nearest enemy non-wall building within sight.
static func _try_acquire(world: World, u: Entity) -> void:
	var sight: int = int(Defs.unit_def(u.type).get("sight", 0)) * Fx.SCALE
	var best: Entity = null
	var best_d := 0
	var best_b: Entity = null
	var best_bd := 0
	for id in world.grid.query(u.pos, sight):
		var c := world.get_entity(id)
		if c == null or not valid_target(u, c):
			continue
		if c.id == u.ignore_id and world.tick < u.ignore_until:
			continue
		var d := dist_to(u, c)
		if d > sight:
			continue
		if c.kind == "unit":
			if best == null or d < best_d:
				best = c
				best_d = d
		elif c.type != "wall":
			if best_b == null or d < best_bd:
				best_b = c
				best_bd = d
	if best == null:
		best = best_b
	if best != null:
		_start_attack(u, best.id)


static func _update_tower(world: World, b: Entity) -> void:
	var def: Dictionary = Defs.building_def(b.type)
	var rng: int = int(def["range"])
	var t := world.get_entity(b.target_id)
	if t == null or t.kind != "unit" or not valid_target(b, t) or dist_to(b, t) > rng:
		b.target_id = -1
		t = null
		if (b.id + world.tick) % ACQUIRE_STAGGER == 0:
			var best_d := 0
			for id in world.grid.query(b.pos, rng):
				var c := world.get_entity(id)
				if c == null or c.kind != "unit" or not valid_target(b, c):
					continue
				var d := dist_to(b, c)
				if d <= rng and (t == null or d < best_d):
					t = c
					best_d = d
			if t != null:
				b.target_id = t.id
	if t != null and b.cooldown == 0:
		_hit(world, b, t, def)
