class_name Economy
extends RefCounted
## Affordability, payment and population rules. Pure functions over World state.


static func can_afford(world: World, player: int, cost: Dictionary) -> bool:
	if player < 0 or player >= world.stock.size():
		return false
	var s: Dictionary = world.stock[player]
	for r in cost:
		if not Defs.RESOURCES.has(r):
			return false
		var amt = cost[r]
		if typeof(amt) != TYPE_INT or amt < 0 or int(s.get(r, 0)) < amt:
			return false
	return true


## All-or-nothing: stock is untouched on failure.
static func pay(world: World, player: int, cost: Dictionary) -> bool:
	if not can_afford(world, player, cost):
		return false
	var s: Dictionary = world.stock[player]
	for r in cost:
		s[r] = int(s.get(r, 0)) - int(cost[r])
	return true


static func refund(world: World, player: int, cost: Dictionary) -> void:
	if player < 0 or player >= world.stock.size():
		return
	var s: Dictionary = world.stock[player]
	for r in cost:
		if Defs.RESOURCES.has(r) and typeof(cost[r]) == TYPE_INT:
			s[r] = int(s.get(r, 0)) + int(cost[r])


## Sum of pop provided by the player's complete buildings, capped at Defs.POP_MAX.
static func pop_cap(world: World, player: int) -> int:
	var total := 0
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "building" and e.owner == player and e.complete:
			total += int(Defs.stat(Defs.building_def(e.type), "pop", 0))
	return mini(total, Defs.POP_MAX)


## Living units plus units queued for training (reserved population).
static func pop_used(world: World, player: int) -> int:
	var total := 0
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.owner != player:
			continue
		if e.kind == "unit":
			total += int(Defs.stat(Defs.unit_def(e.type), "pop", 1))
		elif e.kind == "building":
			for q in e.queue:
				total += int(Defs.stat(Defs.unit_def(q), "pop", 1))
	return total
