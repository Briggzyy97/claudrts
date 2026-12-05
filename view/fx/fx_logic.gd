class_name FxLogic
extends RefCounted
## Pure: turns sim state changes between ticks into visual effect events for one
## player. Call diff() once per sim tick; it keeps the previous snapshot itself.
## Reads the World only (no Node APIs), so it is unit-tested headless.

const DUST_INTERVAL := 4  # ticks between dust puffs of one unit
const RANGED_MIN := 2000  # attack range (milli-tiles) above which shots are bolts
const ALWAYS_WORKING := ["foundry_children", "workshop"]

var _snap: Dictionary = {}  # id -> {kind, type, owner, pos, hp, cooldown, target_id, complete, visible, footprint}
var _last_dust: Dictionary = {}  # unit id -> tick of its last dust event


## Events since the previous call (see the plan: shot, hit, died, destroyed, completed, dust).
## An event needs its entity seen by `player` now or in the previous snapshot.
func diff(world: World, player: int) -> Array:
	var events: Array = []
	var snap: Dictionary = {}
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "resource":
			continue
		var seen := seen_by(world, player, e)
		snap[id] = {
			"kind": e.kind, "type": e.type, "owner": e.owner, "pos": e.pos, "hp": e.hp,
			"cooldown": e.cooldown, "target_id": e.target_id, "complete": e.complete,
			"visible": seen, "footprint": e.footprint,
		}
		var old: Dictionary = _snap.get(id, {})
		if old.is_empty():
			continue
		var any_seen: bool = seen or old.visible
		if e.cooldown > old.cooldown:
			_shot(world, e, snap, any_seen, events)
		if any_seen and e.hp < old.hp:
			events.append({"type": "hit", "id": id, "at": Vector2(e.pos)})
		if any_seen and e.kind == "building" and e.complete and not old.complete:
			events.append({"type": "completed", "at": Vector2(e.pos), "footprint": e.footprint})
		if any_seen and e.kind == "unit" and UnitAnimator.is_moving(old.pos, e.pos):
			if world.tick - int(_last_dust.get(id, -DUST_INTERVAL)) >= DUST_INTERVAL:
				_last_dust[id] = world.tick
				events.append({"type": "dust", "at": Vector2(e.pos)})
	for id in _snap:
		if snap.has(id):
			continue
		var old: Dictionary = _snap[id]
		_last_dust.erase(id)
		if not old.visible:
			continue
		if old.kind == "unit":
			events.append({"type": "died", "id": id, "at": Vector2(old.pos)})
		elif old.kind == "building":
			events.append({"type": "destroyed", "at": Vector2(old.pos), "footprint": old.footprint})
	_snap = snap
	return events


## Cooldown just reset: a shot at the current target (or one that died this very tick).
func _shot(world: World, e: Entity, snap: Dictionary, attacker_seen: bool, events: Array) -> void:
	var t := world.get_entity(e.target_id)
	var to := Vector2.ZERO
	var target_seen := false
	if t != null:
		to = Vector2(t.pos)
		target_seen = bool(snap.get(t.id, {}).get("visible", false)) or bool(_snap.get(t.id, {}).get("visible", false))
	elif _snap.has(e.target_id):
		var old: Dictionary = _snap[e.target_id]
		to = Vector2(old.pos)
		target_seen = old.visible
	else:
		return
	if not (attacker_seen or target_seen):
		return
	events.append({
		"type": "shot", "from_id": e.id, "from": Vector2(e.pos), "to_id": e.target_id, "to": to,
		"ranged": is_ranged_attacker(e),
	})


static func is_ranged_attacker(e: Entity) -> bool:
	if e.kind == "building":
		return true
	return int(Defs.unit_def(e.type).get("range", 0)) > RANGED_MIN


## Whether `player` should see effects of `e`: own entities always; others only while
## currently in view (units via ViewRules; buildings when a footprint tile is visible),
## so remembered buildings in explored fog stay quiet.
static func seen_by(world: World, player: int, e: Entity) -> bool:
	if e.owner == player:
		return true
	if e.kind == "unit":
		return ViewRules.entity_visible_to(world, player, e)
	var size := maxi(e.footprint, 1)
	for dy in size:
		for dx in size:
			if world.is_visible(player, e.tile + Vector2i(dx, dy)):
				return true
	return false


## Complete buildings below half health that `player` can see (sorted ids).
func damaged_buildings(world: World, player: int) -> Array:
	var out: Array = []
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "building" and e.complete and e.hp * 2 < e.max_hp and seen_by(world, player, e):
			out.append(id)
	return out


## Seen, complete buildings that are busy: something queued, or always-working types.
func working_buildings(world: World, player: int) -> Array:
	var out: Array = []
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind != "building" or not e.complete:
			continue
		if (not e.queue.is_empty() or ALWAYS_WORKING.has(e.type)) and seen_by(world, player, e):
			out.append(id)
	return out
