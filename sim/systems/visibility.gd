class_name Visibility
extends RefCounted
## Fog of war: per-player visible grid rebuilt from stamped sight discs; explored is sticky.

const FOUNDATION_SIGHT := 2


static func update(world: World) -> void:
	var n := world.map.size
	for p in world.visible.size():
		world.visible[p].fill(0)
	for id in world.sorted_ids():
		var e: Entity = world.get_entity(id)
		if e == null or e.owner < 0 or e.owner >= world.visible.size():
			continue
		var r := 0
		var c: Vector2i
		if e.kind == "unit":
			r = Stats.unit(world, e.owner, e.type, "sight")
			c = e.tile
		elif e.kind == "building":
			r = Stats.building(world, e.owner, e.type, "sight") if e.complete else FOUNDATION_SIGHT
			c = Fx.to_tile(e.pos)
		else:
			continue
		if r <= 0:
			continue
		var grid: PackedByteArray = world.visible[e.owner]
		var ex: PackedByteArray = world.explored[e.owner]
		for off: Vector2i in world.disc_offsets(r):
			var x := c.x + off.x
			var y := c.y + off.y
			if x >= 0 and y >= 0 and x < n and y < n:
				grid[y * n + x] = 1
				ex[y * n + x] = 1
		world.visible[e.owner] = grid
		world.explored[e.owner] = ex
	world.vis_version += 1
