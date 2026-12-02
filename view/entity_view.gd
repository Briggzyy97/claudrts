class_name EntityView
extends Node3D
## Renders sim entities. One MeshInstance3D per entity id; meshes and materials
## are shared per type/team. Reads the World only.

const TEAM_COLORS := [Color("#3a7bd5"), Color("#d5533a")]
const NEUTRAL_COLOR := Color("#9a9a9a")
const RESOURCE_COLORS := {
	"food_crop": Color("#4caf3a"),
	"scrap_heap": Color("#8b4a2b"),
	"fuel_well": Color("#161616"),
	"tech_cache": Color("#2fd8e0"),
}
const UNIT_HEIGHT := 1.0
const UNIT_RADIUS := 0.3
const HUB_HEIGHT := 2.0
const RESOURCE_MIN_SCALE := 0.35

var nodes: Dictionary = {}  # entity id -> MeshInstance3D
var rings: Dictionary = {}  # entity id -> selection ring MeshInstance3D (child of the entity node)
var selected_ids: Array = []

var _meshes: Dictionary = {}  # key -> Mesh
var _materials: Dictionary = {}  # key -> Material


## Converts sim milli-tile coordinates (float, possibly interpolated) to world space.
static func to_world(milli: Vector2) -> Vector3:
	return Vector3(milli.x / 1000.0, 0.0, milli.y / 1000.0)


func sync(world: World, alpha: float) -> void:
	var seen := {}
	for id in world.entities:
		var e: Entity = world.entities[id]
		seen[id] = true
		var mi: MeshInstance3D = nodes.get(id, null)
		if mi == null:
			mi = _create(e)
			nodes[id] = mi
			add_child(mi)
		_update(mi, e, alpha)
	for id in nodes.keys():
		if not seen.has(id):
			nodes[id].queue_free()
			nodes.erase(id)
			rings.erase(id)
	_refresh_rings()


## Shows a ring under each listed unit; ids without an entity are ignored.
func set_selected(ids: Array) -> void:
	selected_ids = ids.duplicate()
	_refresh_rings()


func _refresh_rings() -> void:
	for id in rings.keys():
		if not selected_ids.has(id) or not nodes.has(id):
			rings[id].queue_free()
			rings.erase(id)
	for id in selected_ids:
		if rings.has(id) or not nodes.has(id):
			continue
		var ring := MeshInstance3D.new()
		ring.name = "SelectionRing"
		ring.mesh = _mesh("ring")
		ring.material_override = _ring_material()
		ring.position = Vector3(0.0, -UNIT_HEIGHT * 0.5 + 0.06, 0.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nodes[id].add_child(ring)
		rings[id] = ring


func _ring_material() -> Material:
	if _materials.has("ring"):
		return _materials["ring"]
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.45, 1.0, 0.55)
	_materials["ring"] = mat
	return mat


func _create(e: Entity) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "%s_%d" % [e.type, e.id]
	match e.kind:
		"unit":
			mi.mesh = _mesh("unit")
			mi.material_override = _team_material(e.owner)
		"building":
			mi.mesh = _mesh("hub")
			mi.material_override = _team_material(e.owner)
		"resource":
			mi.mesh = _mesh(e.type)
			mi.material_override = _resource_material(e.type)
		_:
			mi.mesh = _mesh("unknown")
			mi.material_override = _team_material(-1)
	return mi


func _update(mi: MeshInstance3D, e: Entity, alpha: float) -> void:
	var p := Vector2(e.prev_pos).lerp(Vector2(e.pos), alpha)
	var w := to_world(p)
	match e.kind:
		"unit":
			w.y = UNIT_HEIGHT * 0.5
		"building":
			w.y = HUB_HEIGHT * 0.5
		"resource":
			var full: int = Defs.RESOURCE_NODES.get(e.type, {}).get("amount", 1)
			var ratio := clampf(float(e.amount) / float(maxi(full, 1)), 0.0, 1.0)
			var s := lerpf(RESOURCE_MIN_SCALE, 1.0, ratio)
			mi.scale = Vector3(s, s, s)
			w.y = 0.0  # resource meshes are built with their base at y = 0
	mi.position = w


func _mesh(key: String) -> Mesh:
	if _meshes.has(key):
		return _meshes[key]
	var m: Mesh
	match key:
		"ring":
			var t := TorusMesh.new()
			t.inner_radius = 0.5
			t.outer_radius = 0.6
			t.rings = 24
			t.ring_segments = 6
			var st := SurfaceTool.new()  # flatten so it lies on the ground
			st.append_from(t, 0, Transform3D(Basis.from_scale(Vector3(1, 0.15, 1)), Vector3.ZERO))
			m = st.commit()
		"unit":
			var c := CapsuleMesh.new()
			c.radius = UNIT_RADIUS
			c.height = UNIT_HEIGHT
			m = c
		"hub":
			var b := BoxMesh.new()
			b.size = Vector3(3.0, HUB_HEIGHT, 3.0)
			m = b
		"food_crop":
			var s := SphereMesh.new()  # leafy bush
			s.radius = 0.42
			s.height = 0.7
			m = _lift(s, 0.35)
		"scrap_heap":
			var p := PrismMesh.new()  # heap
			p.size = Vector3(0.9, 0.6, 0.9)
			m = _lift(p, 0.3)
		"fuel_well":
			var cy := CylinderMesh.new()  # drum / wellhead
			cy.top_radius = 0.32
			cy.bottom_radius = 0.38
			cy.height = 0.9
			m = _lift(cy, 0.45)
		"tech_cache":
			var tb := BoxMesh.new()  # crate
			tb.size = Vector3(0.7, 0.55, 0.7)
			m = _lift(tb, 0.275)
		_:
			var ub := BoxMesh.new()
			ub.size = Vector3(0.6, 0.6, 0.6)
			m = _lift(ub, 0.3)
	_meshes[key] = m
	return m


## Bakes a primitive into an ArrayMesh with its base at y = 0 so scaling keeps it grounded.
func _lift(prim: PrimitiveMesh, dy: float) -> Mesh:
	var st := SurfaceTool.new()
	st.append_from(prim, 0, Transform3D(Basis(), Vector3(0, dy, 0)))
	return st.commit()


func _team_material(owner: int) -> Material:
	var key := "team_%d" % owner
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TEAM_COLORS[owner] if owner >= 0 and owner < TEAM_COLORS.size() else NEUTRAL_COLOR
	mat.roughness = 0.55
	_materials[key] = mat
	return mat


func _resource_material(type: String) -> Material:
	var key := "res_" + type
	if _materials.has(key):
		return _materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = RESOURCE_COLORS.get(type, NEUTRAL_COLOR)
	mat.roughness = 0.7
	match type:
		"fuel_well":
			mat.roughness = 0.25
			mat.metallic = 0.4
		"tech_cache":
			mat.emission_enabled = true
			mat.emission = RESOURCE_COLORS["tech_cache"]
			mat.emission_energy_multiplier = 0.6
	_materials[key] = mat
	return mat
