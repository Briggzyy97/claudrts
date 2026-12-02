class_name Combat
extends RefCounted

## Ticks between chase re-plans for one attacker (unless it has arrived and is still out of range).
const REPATH_INTERVAL := 10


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
	if Movement.arrived(u) or world.tick >= u.repath_at:
		_chase(world, u, t)


static func _hit(world: World, u: Entity, t: Entity, def: Dictionary) -> void:
	var armor: int = int(Defs.stat(Defs.unit_def(t.type) if t.kind == "unit" else Defs.building_def(t.type), "armor", 0))
	world.damage(t, maxi(1, int(def["attack"]) - armor), u.id)
	u.cooldown = int(def["cooldown"])


static func _chase(world: World, u: Entity, t: Entity) -> void:
	var goal := t.tile
	if t.kind == "building":
		goal = Pathfinder.approach_tile(world.map, t.tile, Fx.to_tile(u.pos), t.footprint)
	Movement.plan_path(world, u, goal)
	u.repath_at = world.tick + REPATH_INTERVAL


## Target is gone or no longer an enemy. Task 7 adds re-acquisition for military units here.
static func _target_lost(_world: World, u: Entity) -> void:
	Gathering.go_idle(u)


## Hook for Task 7: watchtower targeting (units only, within attack range). Towers never move.
static func _update_tower(_world: World, _b: Entity) -> void:
	pass
