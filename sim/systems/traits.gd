class_name Traits
extends RefCounted
## Enclave traits: a trait's research is paid once (World.trait_paid) and is active only
## while the player owns at least one enclave of that type.


## Called after an enclave changes owner.
static func on_ownership_changed(world: World, _enclave: Entity) -> void:
	recompute(world)


## Grants/revokes each trait's research per player: active iff paid and an owned enclave
## building of that type exists.
static func recompute(world: World) -> void:
	var ids: Array = []
	for rid: String in Defs.RESEARCH:
		if Defs.RESEARCH[rid].has("trait"):
			ids.append(rid)
	ids.sort()
	for p in world.researched.size():
		for rid: String in ids:
			var active: bool = world.trait_paid[p].has(rid) and _owns_enclave(world, p, Defs.RESEARCH[rid]["trait"])
			var has := world.has_research(p, rid)
			if active and not has:
				world.grant_research(p, rid)
			elif not active and has:
				world.revoke_research(p, rid)


static func _owns_enclave(world: World, player: int, type: String) -> bool:
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "building" and e.owner == player and e.type == type:
			return true
	return false
