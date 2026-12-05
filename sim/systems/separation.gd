class_name Separation
extends RefCounted

const MIN_DIST := 600
const MAX_PUSH := 30


## Pushes overlapping units apart (centre distance < MIN_DIST). Pairs are processed once
## (a < b, ascending ids); each push applies immediately and is skipped for a unit whose
## destination tile is impassable. Local one-tile buckets keep this O(N) when spread out.
static func update(world: World) -> void:
	var units: Array = []
	# Vector2i tile (at pass start) -> ascending unit ids; pushes are <= 30 so the 3x3
	# neighbourhood still covers every pair within MIN_DIST.
	var buckets := {}
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind != "unit":
			continue
		units.append(e)
		var key := Fx.to_tile(e.pos)
		if buckets.has(key):
			buckets[key].append(id)
		else:
			buckets[key] = [id]
	if units.size() < 2:
		return
	var moved := {}
	for a: Entity in units:
		var ta := Fx.to_tile(a.pos)
		var cand: Array = []
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var l = buckets.get(Vector2i(ta.x + dx, ta.y + dy), null)
				if l == null:
					continue
				for bid: int in l:
					if bid > a.id:
						cand.append(bid)
		cand.sort()
		for bid: int in cand:
			var b: Entity = world.entities[bid]
			var dx := b.pos.x - a.pos.x
			var dy := b.pos.y - a.pos.y
			var d2 := dx * dx + dy * dy
			if d2 >= MIN_DIST * MIN_DIST:
				continue
			var d := Fx.isqrt(d2)
			var p := mini((MIN_DIST - d) / 2, MAX_PUSH)
			var push: Vector2i
			if d == 0:
				if (a.id + bid) % 2 == 0:
					push = Vector2i(p, 0)
				else:
					push = Vector2i(0, p)
			else:
				push = Vector2i(dx * p / d, dy * p / d)
			_nudge(world, a, -push)
			_nudge(world, b, push)
			moved[a.id] = a
			moved[bid] = b
	for e: Entity in moved.values():
		e.tile = Fx.to_tile(e.pos)


static func _nudge(world: World, u: Entity, delta: Vector2i) -> void:
	var np := u.pos + delta
	if np.x < 0 or np.y < 0 or not world.map.is_passable(Fx.to_tile(np)):
		return
	u.pos = np
