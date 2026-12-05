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
## An idle guard at home regains 1 hp this often.
const GUARD_REGEN_TICKS := 20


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
				if _is_guard(e) and not _guard_may_chase(world, e):
					_guard_return(world, e)
				else:
					_update_attacker(world, e)
			elif e.order == "move" and _is_guard(e):
				_update_returning_guard(world, e)
			elif e.order == "move" and e.amove_goal.x >= 0 and is_military(e):
				if _retaliate_amove(world, e):
					continue
				if (e.id + world.tick) % ACQUIRE_STAGGER == 0:
					_try_acquire(world, e)
			elif e.order == "idle" and is_military(e):
				if _is_guard(e):
					_update_idle_guard(world, e)
				else:
					_update_idle_military(world, e)
		elif e.kind == "building":
			e.cooldown = maxi(0, e.cooldown - 1)
			if e.complete and Stats.building(world, e.owner, e.type, "attack") > 0:
				_update_tower(world, e)


static func valid_target(u: Entity, t: Entity) -> bool:
	return hostile(u.owner, t)


## Whether an attacker owned by `owner` (-1 = neutral) may attack t: units and buildings of
## another owner, never resources or invulnerable buildings; neutrals never fight neutrals.
static func hostile(owner: int, t: Entity) -> bool:
	if t == null or t.owner == owner or (owner < 0 and t.owner < 0):
		return false
	if t.kind == "building":
		return not bool(Defs.building_def(t.type).get("invulnerable", false))
	return t.kind == "unit"


static func _is_guard(u: Entity) -> bool:
	return u.owner < 0 and u.home_id >= 0


## Guard keeps its target only while it is a valid unit target within the leash of home.
static func _guard_may_chase(world: World, g: Entity) -> bool:
	var home := world.get_entity(g.home_id)
	var t := world.get_entity(g.target_id)
	if not valid_target(g, t) or (t.kind != "unit"):
		return false
	if home == null:
		return true  # orphaned guard: plain fight
	return Fx.dist(t.pos, home.pos) <= Defs.GUARD_LEASH * Fx.SCALE


## Drops the current target and walks back to the home tile (idle once there).
static func _guard_return(world: World, g: Entity) -> void:
	Gathering.go_idle(g)
	g.auto_target = false
	_guard_walk_home(world, g)


## A guard within one tile of its home tile counts as home (the tile may be occupied or
## walled in), as does one whose home tile cannot be walked to at all.
static func _guard_at_home(world: World, g: Entity) -> bool:
	return g.home_tile.x < 0 or _cheb(g.tile, g.home_tile) <= 1 or not world.map.is_passable(g.home_tile)


static func _guard_walk_home(world: World, g: Entity) -> void:
	if _guard_at_home(world, g):
		return
	g.order = "move"
	Movement.plan_path(world, g, g.home_tile)


## A guard walking home that is hit by a player unit within the leash fights back.
static func _update_returning_guard(world: World, g: Entity) -> void:
	var home := world.get_entity(g.home_id)
	if home != null:
		_retaliate(world, g, home)


## Starts attacking the last attacker if it is a player unit within the leash of home.
static func _retaliate(world: World, g: Entity, home: Entity) -> bool:
	var a := world.get_entity(g.last_attacker)
	g.last_attacker = -1
	if a != null and a.kind == "unit" and a.owner >= 0 and valid_target(g, a) \
			and Fx.dist(a.pos, home.pos) <= Defs.GUARD_LEASH * Fx.SCALE \
			and not (a.id == g.ignore_id and world.tick < g.ignore_until):
		_start_attack(g, a.id)
		return true
	return false


static func _update_idle_guard(world: World, g: Entity) -> void:
	var home := world.get_entity(g.home_id)
	if home == null:
		g.last_attacker = -1
		return
	if _retaliate(world, g, home):
		return
	if g.hp < g.max_hp and _guard_at_home(world, g) and (g.id + world.tick) % GUARD_REGEN_TICKS == 0:
		g.hp += 1
	if (g.id + world.tick) % ACQUIRE_STAGGER != 0:
		return
	if not _try_acquire_guard(world, g, home):
		_guard_walk_home(world, g)


## Nearest player unit within GUARD_RADIUS of the home centre (ties: lower id).
static func _try_acquire_guard(world: World, g: Entity, home: Entity) -> bool:
	var radius := Defs.GUARD_RADIUS * Fx.SCALE
	var best: Entity = null
	var best_d := 0
	for id in world.grid.query(home.pos, radius):
		var c := world.get_entity(id)
		if c == null or c.kind != "unit" or c.owner < 0:
			continue
		if c.id == g.ignore_id and world.tick < g.ignore_until:
			continue
		var d := Fx.dist(c.pos, home.pos)
		if d > radius:
			continue
		var gd := Fx.dist(g.pos, c.pos)
		if best == null or gd < best_d:  # query is ascending by id, so ties keep the lower id
			best = c
			best_d = gd
	if best == null:
		return false
	_start_attack(g, best.id)
	return true


static func _update_attacker(world: World, u: Entity) -> void:
	var t := world.get_entity(u.target_id)
	if not valid_target(u, t):
		_target_lost(world, u)
		return
	if dist_to(u, t) <= Stats.unit(world, u.owner, u.type, "range"):
		u.path = []
		u.path_pending = false
		if u.cooldown == 0:
			_hit(world, u, t)
		return
	var def_sight := Stats.unit(world, u.owner, u.type, "sight") * Fx.SCALE * 3 / 2
	if is_military(u) and u.auto_target and dist_to(u, t) > def_sight:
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


static func is_military(u: Entity) -> bool:
	return u.kind == "unit" and bool(Defs.unit_def(u.type).get("military", false))


## Chase abandoned: idle; military units skip this target for a while when it is unreachable.
static func _give_up(world: World, u: Entity, t: Entity, unreachable: bool) -> void:
	if unreachable and is_military(u):
		u.ignore_id = t.id
		u.ignore_until = world.tick + IGNORE_TICKS
	Gathering.go_idle(u)
	_resume_amove(world, u)


## An attack-moving unit whose fight ended heads on to its attack-move goal.
static func _resume_amove(world: World, u: Entity) -> void:
	if u.amove_goal.x < 0 or u.order != "idle":
		return
	u.order = "move"
	Movement.plan_path(world, u, u.amove_goal)


static func _hit(world: World, u: Entity, t: Entity) -> void:
	var armor: int = Stats.entity(world, t, "armor")
	var cooldown: int = Stats.entity(world, u, "cooldown", 1)
	var attack: int = Stats.entity(world, u, "attack")
	if t.kind == "building" and u.kind == "unit":
		attack += Stats.unit(world, u.owner, u.type, "siege")
	world.damage(t, maxi(1, attack - armor), u.id)
	u.cooldown = cooldown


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
	if _is_guard(u):
		_guard_walk_home(world, u)
	elif is_military(u):
		_try_acquire(world, u)
		_resume_amove(world, u)


## A moving attack-mover fights back against a living hostile unit that hit it, if within the leash.
static func _retaliate_amove(world: World, u: Entity) -> bool:
	var a := world.get_entity(u.last_attacker)
	u.last_attacker = -1
	var leash := Stats.unit(world, u.owner, u.type, "sight") * Fx.SCALE * 3 / 2
	if a != null and a.kind == "unit" and valid_target(u, a) and dist_to(u, a) <= leash \
			and not (a.id == u.ignore_id and world.tick < u.ignore_until):
		_start_attack(u, a.id)
		return true
	return false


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
	var sight: int = Stats.unit(world, u.owner, u.type, "sight") * Fx.SCALE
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
	var rng: int = Stats.building(world, b.owner, b.type, "range")
	var t := world.get_entity(b.target_id)
	if t == null or t.kind != "unit" or t.owner < 0 or not valid_target(b, t) or dist_to(b, t) > rng:
		b.target_id = -1
		t = null
		if (b.id + world.tick) % ACQUIRE_STAGGER == 0:
			var best_d := 0
			for id in world.grid.query(b.pos, rng):
				var c := world.get_entity(id)
				if c == null or c.kind != "unit" or c.owner < 0 or not valid_target(b, c):
					continue  # towers leave neutral guards alone
				var d := dist_to(b, c)
				if d <= rng and (t == null or d < best_d):
					t = c
					best_d = d
			if t != null:
				b.target_id = t.id
	if t != null and b.cooldown == 0:
		_hit(world, b, t)
