class_name AlertLog
extends RefCounted
## Derives "under attack" alerts by comparing the local player's hp between frames.
## Pure (no Node APIs); time is sim ticks so it is deterministic.

const RADIUS := 8  # tiles (Chebyshev)
const WINDOW := 200  # ticks (10 s at 20 Hz)

var latest: Dictionary = {}  # last raised alert, {} until one exists
var _hp: Dictionary = {}  # id -> hp of the player's own entities
var _recent: Array = []  # alerts raised within WINDOW
var _last: Dictionary = {}  # id -> {tile, kind, farm_empty} of the player's own entities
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
		last[id] = {"tile": _tile_of(e), "kind": e.kind, "farm_empty": e.type == "farm" and e.amount <= 0}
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
	# Own entities that vanished since the last call: killed (a depleted farm is expected).
	for id in _last:
		if last.has(id):
			continue
		var gone: Dictionary = _last[id]
		if gone.farm_empty or _throttled(gone.tile):
			continue
		var alert := {"tile": gone.tile, "kind": gone.kind, "tick": now_ticks}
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
		return e.tile
	return Vector2i(e.pos.x / 1000, e.pos.y / 1000)


static func banner_text(kind: String) -> String:
	return "Your base is under attack" if kind == "building" else "Your units are under attack"
