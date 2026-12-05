class_name EntityView
extends Node3D
## Renders sim entities. One MeshInstance3D per entity id; meshes and materials
## are shared per type/team (VoxelModels, with a team cube for unknown types, +
## fogged ShaderMaterials).
## Hides entities the local player can't see (ViewRules). Reads the World only.

const TEAM_COLORS := [Color("#3a7bd5"), Color("#d5533a")]
const NEUTRAL_COLOR := Color("#d2a94e")  # neutral stone/gold: enclaves and their guards
const RESOURCE_MIN_SCALE := 0.35
const SCAFFOLD_MIN_SCALE := 0.15
const UNIT_BAR_TOP := 1.0
const REVEAL_ALL := 1000.0  # reveal height that shows the whole model
const RING_COLOR := Color(0.5, 1.0, 0.58)  # selection ring: team-agnostic bright green
const RING_INNER := 0.53
const RING_OUTER := 0.6

var player := 0
var nodes: Dictionary = {}  # entity id -> MeshInstance3D
var rings: Dictionary = {}  # entity id -> selection ring MeshInstance3D (child of the entity node)
var sites: Dictionary = {}  # building id -> construction frame MeshInstance3D (child)
var selected_ids: Array = []
var footprints: Dictionary = {}  # building id -> footprint (selection ring size)

var _selected_set: Dictionary = {}
var _meshes: Dictionary = {}  # key -> Mesh
var _materials: Dictionary = {}  # key -> Material
var _heights: Dictionary = {}  # type -> drawn top height (metres)
var _reveals: Dictionary = {}  # incomplete building id -> reveal height last sent to its instance
var _was_visible: Dictionary = {}  # unit id -> shown on the previous sync (corpses only for seen deaths)
var _base_pos: Dictionary = {}  # unit node -> un-animated interpolated position
var _time := 0.0
var _last_now := -1.0
var _corpses: CorpseView


## Converts sim milli-tile coordinates (float, possibly interpolated) to world space.
static func to_world(milli: Vector2) -> Vector3:
	return Vector3(milli.x / 1000.0, 0.0, milli.y / 1000.0)


## Builds and caches the mesh and drawn height of every voxel model type, so no
## mesh is built mid-game when a type is first seen. Called once at game start.
func warm_meshes() -> void:
	for type in warm_types():
		var m := _mesh(type)
		if not _heights.has(type):
			_heights[type] = m.get_aabb().end.y  # == VoxelModels.height, without a rebuild


## Entity model types (units, buildings incl. the site frame, resources); MapView
## builds the nature props itself, so they are not warmed here.
static func warm_types() -> Array:
	return VoxelModels.types().filter(func(t): return not NatureModels.PROPS.has(t))


## Height above the ground of the entity's drawn top (incomplete buildings: the reveal line).
## Voxel model heights are computed once per type and cached on this view.
func top_height(e: Entity) -> float:
	if not _heights.has(e.type):
		_heights[e.type] = VoxelModels.height(e.type)
	var h: float = _heights[e.type]
	if e.kind == "building" and not e.complete:
		h *= scaffold_scale(e)
	return h


## Model-space height (metres) above which an incomplete building is cut away by
## the reveal material; complete buildings (and anything else) show everything.
func reveal_height(e: Entity) -> float:
	if e.kind != "building" or e.complete:
		return REVEAL_ALL
	return top_height(e)


static func scaffold_scale(e: Entity) -> float:
	var bt: int = Defs.building_def(e.type).get("build_ticks", 1)
	return clampf(float(e.progress) / float(maxi(bt, 1)), SCAFFOLD_MIN_SCALE, 1.0)


## `now`: real time in seconds (drives walk/gather animation and corpse fading).
func sync(world: World, alpha: float, now: float = 0.0) -> void:
	var dt := 0.0 if _last_now < 0.0 else maxf(now - _last_now, 0.0)
	_last_now = now
	_time = now
	if _corpses == null:
		_corpses = CorpseView.new()
		_corpses.name = "Corpses"
		add_child(_corpses)
	_corpses.advance(dt)
	for id in world.entities:
		var e: Entity = world.entities[id]
		var mi: MeshInstance3D = nodes.get(id, null)
		if mi == null:
			mi = _create(e)
			nodes[id] = mi
			add_child(mi)
		var shown := ViewRules.entity_visible_to(world, player, e)
		mi.visible = shown
		if e.kind == "unit":
			_was_visible[id] = shown
		if shown:
			_update(mi, e, alpha, world)
	for id in nodes.keys():
		if not world.entities.has(id):
			if _was_visible.get(id, false):
				_spawn_corpse(nodes[id])
			_was_visible.erase(id)
			_base_pos.erase(nodes[id])
			nodes[id].queue_free()
			nodes.erase(id)
			rings.erase(id)
			sites.erase(id)
			footprints.erase(id)
			_reveals.erase(id)
	_refresh_rings()


func _spawn_corpse(mi: MeshInstance3D) -> void:
	if mi.get_meta("kind", "") != "unit":
		return
	var base := Transform3D(Basis.from_euler(Vector3(0.0, mi.rotation.y, 0.0)).scaled(mi.scale), _base_pos.get(mi, mi.position))
	_corpses.spawn(mi.mesh, _corpse_material(mi.material_override), base)


## Darkened copy of a unit material (albedo_color 0.6), cached per source material.
func _corpse_material(src: Material) -> Material:
	var key := "corpse_%d" % src.get_instance_id() if src != null else "corpse_none"
	if _materials.has(key):
		return _materials[key]
	var mat: Material = null
	if src is ShaderMaterial:
		mat = src.duplicate()
		mat.set_shader_parameter("albedo_color", Color(0.6, 0.6, 0.6, 1.0))
	_materials[key] = mat
	return mat


## Shows a ring under each listed unit; ids without an entity are ignored.
func set_selected(ids: Array) -> void:
	selected_ids = ids.duplicate()
	_selected_set.clear()
	for id in selected_ids:
		_selected_set[id] = true
	_refresh_rings()


func is_selected(id: int) -> bool:
	return _selected_set.has(id)


func _refresh_rings() -> void:
	for id in rings.keys():
		if not _selected_set.has(id) or not nodes.has(id):
			rings[id].queue_free()
			rings.erase(id)
	for id in selected_ids:
		if rings.has(id) or not nodes.has(id):
			continue
		var ring := MeshInstance3D.new()
		ring.name = "SelectionRing"
		ring.mesh = ring_mesh()
		ring.material_override = _ring_material()
		ring.position = Vector3(0.0, 0.06, 0.0)
		if footprints.has(id):
			var r: float = footprints[id] * 0.95
			ring.scale = Vector3(r, 1.0, r)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fill := MeshInstance3D.new()
		fill.name = "Fill"
		fill.mesh = _mesh("ring_fill")
		fill.material_override = _ring_fill_material()
		fill.position = Vector3(0.0, -0.005, 0.0)
		fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.add_child(fill)
		nodes[id].add_child(ring)
		rings[id] = ring


func _ring_material() -> Material:
	if _materials.has("ring"):
		return _materials["ring"]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = RING_COLOR
	_materials["ring"] = mat
	return mat


## Translucent fill inside the ring: the disc's vertex alpha fades from the rim inwards.
func _ring_fill_material() -> Material:
	if _materials.has("ring_fill"):
		return _materials["ring_fill"]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = RING_COLOR
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials["ring_fill"] = mat
	return mat


## Shared flat selection/capture ring mesh (unit radius ~0.58, lies on y = 0).
func ring_mesh() -> Mesh:
	return _mesh("ring")


## Flat annulus (or, inner 0, a disc) in the XZ plane facing up. Vertex alpha:
## a_in at the inner edge, a_out at the outer edge.
static func _flat_ring(r_in: float, r_out: float, segments: int, a_in: float, a_out: float) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var i0 := Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var i1 := Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		var o0 := Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var o1 := Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		var ci := Color(1, 1, 1, a_in)
		var co := Color(1, 1, 1, a_out)
		for v in [[i0, ci], [o0, co], [o1, co], [i0, ci], [o1, co], [i1, ci]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	return st.commit()


func _create(e: Entity) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "%s_%d" % [e.type, e.id]
	mi.mesh = _mesh(e.type)
	match e.kind:
		"resource":
			mi.material_override = _resource_material(e.type)
		"building":
			footprints[e.id] = maxi(e.footprint, 1)
			mi.material_override = _team_material(e.owner, not e.complete)
			var site := MeshInstance3D.new()
			site.name = "Site"
			site.mesh = _mesh("site")
			site.material_override = _team_material(e.owner, false)
			site.visible = not e.complete
			site.scale = Vector3(footprints[e.id], 1.0, footprints[e.id])
			mi.add_child(site)
			sites[e.id] = site
		_:
			mi.material_override = _team_material(e.owner, false)
			mi.set_meta("kind", "unit")
	return mi


func _update(mi: MeshInstance3D, e: Entity, alpha: float, world: World) -> void:
	var p := Vector2(e.prev_pos).lerp(Vector2(e.pos), alpha)
	var w := to_world(p)
	match e.kind:
		"unit":
			var dir := Vector2(e.pos - e.prev_pos)
			if e.order == "attack" and world.entities.has(e.target_id):
				dir = Vector2(world.entities[e.target_id].pos - e.pos)
			if dir.length_squared() > 1.0:
				mi.rotation.y = atan2(-dir.x, -dir.y)  # mesh faces -Z
			var pose := UnitAnimator.pose(_anim_state(e, world), _time)
			mi.rotation.x = pose.tilt
			var fwd := Vector3(-sin(mi.rotation.y), 0.0, -cos(mi.rotation.y))
			_base_pos[mi] = w
			w += pose.offset + fwd * pose.lunge
		"building":
			_update_building(mi, e)
		"resource":
			var full: int = Defs.RESOURCE_NODES.get(e.type, {}).get("amount", 1)
			var ratio := clampf(float(e.amount) / float(maxi(full, 1)), 0.0, 1.0)
			var s := lerpf(RESOURCE_MIN_SCALE, 1.0, ratio)
			mi.scale = Vector3(s, s, s)
	mi.position = w


## Animation inputs for a unit, derived from sim state (cooldown phase, movement, gather state).
func _anim_state(e: Entity, world: World) -> Dictionary:
	var def := Defs.unit_def(e.type)
	var max_cd: int = maxi(def.get("cooldown", 1), 1)
	return {
		"moving": UnitAnimator.is_moving(e.prev_pos, e.pos),
		"speed": float(def.get("speed", 54)) * float(World.TICK_RATE) / 1000.0,
		"ranged": UnitAnimator.is_ranged(e.type),
		"attacking": e.cooldown > 0 and world.entities.has(e.target_id),
		"attack_phase": 1.0 - float(e.cooldown) / float(max_cd),
		"gathering": e.gather_state == "harvesting",
		"seed": e.id,
	}


## Incomplete: the full-size model with the team's reveal material, cut at
## reveal_height (a per-instance shader parameter, so one material per team),
## inside the site frame. Complete: the solid material, frame hidden.
func _update_building(mi: MeshInstance3D, e: Entity) -> void:
	var site: MeshInstance3D = sites.get(e.id, null)
	var mat := _team_material(e.owner, not e.complete)
	if mi.material_override != mat:
		mi.material_override = mat
	if e.complete:
		_reveals.erase(e.id)
	else:
		var rh := reveal_height(e)
		if _reveals.get(e.id, -1.0) != rh:
			mi.set_instance_shader_parameter("reveal_height", rh)
			_reveals[e.id] = rh
	if site != null:
		site.visible = not e.complete


func _mesh(key: String) -> Mesh:
	if _meshes.has(key):
		return _meshes[key]
	var m: Mesh
	match key:
		"ring":
			m = _flat_ring(RING_INNER, RING_OUTER, 40, 1.0, 1.0)
		"ring_fill":
			m = _flat_ring(0.0, RING_INNER, 40, 0.04, 0.3)
		_:
			m = VoxelModels.mesh(key)
			if m == null:
				m = VoxelModels.fallback_mesh()
	_meshes[key] = m
	return m


## Shared per team: the solid material, or (reveal) the construction-reveal one.
func _team_material(owner: int, reveal: bool) -> Material:
	var key := "team_%d_%s" % [owner, "reveal" if reveal else "solid"]
	if _materials.has(key):
		return _materials[key]
	var col: Color = TEAM_COLORS[owner] if owner >= 0 and owner < TEAM_COLORS.size() else NEUTRAL_COLOR
	var mat := FogView.lit_material({
		"use_vertex_color": true,
		"use_team_mask": true,
		"team_color": col,
		"roughness": 0.6,
	}, reveal)
	_materials[key] = mat
	return mat


func _resource_material(type: String) -> Material:
	var key := "res_" + type
	if _materials.has(key):
		return _materials[key]
	var params := {"use_vertex_color": true, "roughness": 0.7}
	match type:
		"fuel_well":
			params["roughness"] = 0.25
			params["metallic"] = 0.4
		"tech_cache":
			params["emission_color"] = Color("#2fd8e0")
			params["emission_energy"] = 0.6
	var mat := FogView.lit_material(params)
	_materials[key] = mat
	return mat
