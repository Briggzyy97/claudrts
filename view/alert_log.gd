class_name AlertLog
extends RefCounted
## Derives "under attack" alerts by comparing the local player's hp between frames.
## Pure (no Node APIs); time is sim ticks so it is deterministic.

const RADIUS := 8  # tiles (Chebyshev)
const WINDOW := 200  # ticks (10 s at 20 Hz)
const RECENT_HIT := 60  # ticks; a vanished building only alerts if it lost hp this recently

var latest: Dictionary = {}  # last raised alert, {} until one exists
var _hp: Dictionary = {}  # id -> hp of the player's own entities
var _recent: Array = []  # alerts raised within WINDOW
var _last: Dictionary = {}  # id -> {tile, kind, hit_tick, enclave} of the player's own entities
var _last_tick := -1  # tick of the previous update; repeated calls on the same tick are skipped


## Returns the alerts newly raised this call: {tile: Vector2i, kind, tick}.
func update(world: World, player: int, now_ticks: int) -> Array:
	var out: Array = []
	if now_ticks == _last_tick:
		return out
	_last_tick = now_ticks
	_recent = _recent.filter(func(a): return now_ticks - a.tick < WINDOW)
	var snap: Dictionary = {}
	var last: Dictionary = {}
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.owner != player or (e.kind != "unit" and e.kind != "building"):
			continue
		snap[id] = e.hp
		var hit_tick: int = _last[id].hit_tick if _last.has(id) else -1000000
		if _hp.has(id) and e.hp < _hp[id]:
			hit_tick = now_ticks
		last[id] = {"tile": _tile_of(e), "kind": e.kind, "hit_tick": hit_tick,
			"enclave": e.kind == "building" and Defs.building_def(e.type).get("enclave", false)}
		if not _hp.has(id) or e.hp >= _hp[id]:
			continue
		if not _hostile_source(world, e, player):
			continue
		var tile := _tile_of(e)
		if _throttled(tile):
			continue
		var alert := {"tile": tile, "kind": e.kind, "tick": now_ticks}
		_recent.append(alert)
		out.append(alert)
		latest = alert
	# Own entities gone since the last call. Units always alert. A building alerts only if
	# it lost hp within RECENT_HIT ticks; one that vanishes otherwise was used up (an
	# emptied farm, even one damaged long ago) and stays quiet. A building still in the world under another owner
	# is a captured enclave.
	for id in _last:
		if last.has(id):
			continue
		var gone: Dictionary = _last[id]
		var kind: String = gone.kind
		if gone.enclave and world.get_entity(id) != null:
			kind = "enclave"
		elif kind == "building" and now_ticks - int(gone.hit_tick) > RECENT_HIT:
			continue
		if _throttled(gone.tile):
			continue
		var alert := {"tile": gone.tile, "kind": kind, "tick": now_ticks}
		_recent.append(alert)
		out.append(alert)
		latest = alert
	_hp = snap
	_last = last
	return out


func _hostile_source(world: World, e: Entity, player: int) -> bool:
	var a := world.get_entity(e.last_attacker)
	return a == null or a.owner != player


func _throttled(tile: Vector2i) -> bool:
	for a in _recent:
		var t: Vector2i = a.tile
		if maxi(absi(t.x - tile.x), absi(t.y - tile.y)) <= RADIUS:
			return true
	return false


static func _tile_of(e: Entity) -> Vector2i:
	if e.kind == "building":
		return e.tile + Vector2i(e.footprint / 2, e.footprint / 2)
	return Vector2i(e.pos.x / 1000, e.pos.y / 1000)


static func banner_text(kind: String) -> String:
	if kind == "enclave":
		return "Enclave lost"
	return "Your base is under attack" if kind == "building" else "Your units are under attack"
