class_name Stats
extends RefCounted
## Effective unit/building stats: def base value plus the owner's researched effects.
## value = (base + add_sum) * (100 + pct_sum) / 100 (truncating), then floored.
## Called per entity per tick, so effect lists are cached on the World per player.


static func unit(world: World, owner: int, type: String, key: String, default: int = 0) -> int:
	return _value(world, owner, "unit", type, key, Defs.unit_def(type).get(key, default))


static func building(world: World, owner: int, type: String, key: String, default: int = 0) -> int:
	return _value(world, owner, "building", type, key, Defs.building_def(type).get(key, default))


## Same as unit()/building() for an entity of either kind.
static func entity(world: World, e: Entity, key: String, default: int = 0) -> int:
	if e.kind == "unit":
		return unit(world, e.owner, e.type, key, default)
	return building(world, e.owner, e.type, key, default)


## A match hits when it equals the type or is one of its tags.
static func matches(scope: String, type: String, match: String) -> bool:
	if match == type:
		return true
	var tags: Array = Defs.UNIT_TAGS.get(type, []) if scope == "unit" else Defs.BUILDING_TAGS.get(type, [])
	return tags.has(match)


static func _value(world: World, owner: int, scope: String, type: String, key: String, base: int) -> int:
	var fx: Array = world.research_effects(owner)
	if fx.is_empty():
		return base
	var add := 0
	var pct := 0
	for eff: Dictionary in fx:
		if eff["stat"] == key and eff["scope"] == scope and matches(scope, type, eff["match"]):
			add += int(eff.get("add", 0))
			pct += int(eff.get("pct", 0))
	if add == 0 and pct == 0:
		return base
	return _floor(key, (base + add) * (100 + pct) / 100)


static func _floor(key: String, v: int) -> int:
	match key:
		"speed", "cooldown", "gather_ticks":
			return maxi(1, v)
		"farm_harvest_pct":
			return maxi(-90, v)
	return maxi(0, v)
