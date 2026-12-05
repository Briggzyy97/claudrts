class_name Construction
extends RefCounted


static func update(world: World) -> void:
	for id in world.sorted_ids():
		var u: Entity = world.get_entity(id)
		if u == null or u.kind != "unit" or u.order != "build":
			continue
		var b := world.get_entity(u.target_id)
		if b == null or b.kind != "building":
			Gathering.go_idle(u)
			continue
		if b.complete:
			_finish(world, u, b)
			continue
		if not Movement.arrived(u):
			continue
		if not Gathering.tile_adjacent(Fx.to_tile(u.pos), b):
			# pushed out of the ring (separation): walk back; path_ready idles it if unreachable
			Movement.plan_path(world, u, Pathfinder.approach_tile(world.map, b.tile, Fx.to_tile(u.pos), b.footprint))
			continue
		_add_progress(world, b)
		if b.complete:
			_finish(world, u, b)


static func _add_progress(world: World, b: Entity) -> void:
	var def: Dictionary = Defs.building_def(b.type)
	var total: int = def["build_ticks"]
	var old := b.progress
	b.progress = mini(old + 1, total)
	b.hp += b.max_hp * b.progress / total - b.max_hp * old / total
	if b.progress >= total:
		b.complete = true
		b.hp = mini(b.hp, b.max_hp)
		b.amount = Stats.building(world, b.owner, b.type, "food")


## The foundation is done: a farm's builders harvest it, everyone else goes idle.
static func _finish(world: World, u: Entity, b: Entity) -> void:
	if b.type == "farm" and b.owner == u.owner:
		Gathering.start_gather(world, u, b)
	else:
		Gathering.go_idle(u)


## Called by Movement.service_paths when a builder's queued path is computed: the
## builder goes idle if the path cannot end next to its foundation.
static func path_ready(world: World, u: Entity) -> void:
	var b := world.get_entity(u.target_id)
	if b != null and not b.complete and not Gathering.path_reaches(u, b):
		Gathering.go_idle(u)
