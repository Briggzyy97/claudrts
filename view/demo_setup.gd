class_name DemoSetup
extends RefCounted
## Pure, deterministic scenario helpers for demo flags and the --raid option.
## They mutate the world they are given (spawning units) and return the commands
## to apply; no Node APIs, so they run headless in tests.


## 8 militia + 4 crossbows per player, ~6 tiles apart around the map centre
## (player 0 west, player 1 east, crossbows behind the militia). Returns one
## attack command per side against the enemy unit nearest to that side's centroid.
static func battle(world: World) -> Array:
	var c := Vector2i(world.map.size / 2, world.map.size / 2)
	var used := {}
	var sides: Array = [[], []]
	for p in 2:
		var dir := -1 if p == 0 else 1
		for i in 8:
			var want := c + Vector2i(dir * (3 + i / 4), -2 + i % 4)
			sides[p].append(_spawn_near(world, p, "militia", want, used).id)
		for i in 4:
			var want := c + Vector2i(dir * 6, -2 + i)
			sides[p].append(_spawn_near(world, p, "crossbow", want, used).id)
	var cmds: Array = []
	for p in 2:
		var target := _nearest_to_centroid(world, sides[p], sides[1 - p])
		if target != -1:
			cmds.append(Commands.attack(p, sides[p], target))
	return cmds


## Spawns 6 militia for `attacker` beside its hub; returns one attack command
## (all 6) against the other player's hub. Empty if either hub is missing.
static func raid_commands(world: World, attacker: int) -> Array:
	var mine := _hub(world, attacker)
	var theirs := _hub(world, 1 - attacker)
	if mine == null or theirs == null:
		return []
	var used := {}
	var ids: Array = []
	var centre := Vector2i(mine.pos.x / Fx.SCALE, mine.pos.y / Fx.SCALE)
	for i in 6:
		ids.append(_spawn_near(world, attacker, "militia", centre + Vector2i(-2 + i, 3), used).id)
	return [Commands.attack(attacker, ids, theirs.id)]


static func _hub(world: World, player: int) -> Entity:
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "building" and e.type == "hub" and e.owner == player:
			return e
	return null


## Spawns on the nearest passable tile to `want` (square rings outward, fixed
## scan order) that is not in `used` and holds no other unit.
static func _spawn_near(world: World, owner: int, type: String, want: Vector2i, used: Dictionary) -> Entity:
	if used.is_empty():
		for id in world.sorted_ids():
			var e: Entity = world.entities[id]
			if e.kind == "unit":
				used[e.tile] = true
	for r in world.map.size:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var t := want + Vector2i(dx, dy)
				if not used.has(t) and world.map.is_passable(t):
					used[t] = true
					return world.spawn_unit(owner, type, t)
	return world.spawn_unit(owner, type, Pathfinder.nearest_passable(world.map, want))


static func _nearest_to_centroid(world: World, own: Array, foes: Array) -> int:
	if own.is_empty() or foes.is_empty():
		return -1
	var sx := 0
	var sy := 0
	for id in own:
		var e: Entity = world.entities[id]
		sx += e.pos.x
		sy += e.pos.y
	var cen := Vector2i(sx / own.size(), sy / own.size())
	var best := -1
	var best_d := 0
	for id in foes:
		var e: Entity = world.entities[id]
		var d := Fx.dist(e.pos, cen)
		if best == -1 or d < best_d:
			best = id
			best_d = d
	return best
