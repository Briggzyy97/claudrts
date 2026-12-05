extends TestCase

const UNITS := ["scavenger", "militia", "crossbow", "warden", "sentinel", "bone_rider", "war_rig"]
const PLAYER_UNITS := ["scavenger", "militia", "crossbow", "bone_rider", "war_rig"]
const GUARDS := ["warden", "sentinel"]
const BIG := ["bone_rider", "war_rig"]
## Forward feature colour per unit (weapon tip / beast skull / ram blade).
const FRONT_MARKER := {
	"militia": Palette.METAL, "crossbow": Palette.METAL, "warden": Palette.METAL,
	"sentinel": Palette.METAL, "bone_rider": Palette.BONE, "war_rig": Palette.METAL,
}


func _marker_counts(g: VoxelGrid, c: Color) -> Vector2i:
	var front := 0
	var back := 0
	for z in g.size.z:
		for y in g.size.y:
			for x in g.size.x:
				var v: Variant = g.get_v(Vector3i(x, y, z))
				if v != null and v == c:
					if z * 2 < g.size.z:
						front += 1
					else:
						back += 1
	return Vector2i(front, back)


func _min_z_colours(g: VoxelGrid) -> Array:
	for z in g.size.z:
		var cols := []
		for y in g.size.y:
			for x in g.size.x:
				var v: Variant = g.get_v(Vector3i(x, y, z))
				if v != null:
					cols.append(v)
		if not cols.is_empty():
			return cols
	return []


func test_all_units_have_models() -> void:
	for k in Defs.UNITS:
		assert_true(VoxelModels.has_model(k), "model for %s" % k)
		assert_true(VoxelModels.grid(k) != null, "grid for %s" % k)
		assert_true(VoxelModels.mesh(k) != null, "mesh for %s" % k)


func test_unit_sizes() -> void:
	for k in UNITS:
		var g := VoxelModels.grid(k)
		var lim := Vector3i(20, 28, 28) if k in BIG else Vector3i(16, 24, 24)
		assert_true(g.size.x <= lim.x and g.size.y <= lim.y and g.size.z <= lim.z, "%s size %s" % [k, g.size])
		var h := VoxelModels.height(k)
		assert_true(h >= 0.6 and h <= 1.8, "%s height %f" % [k, h])
		var top := VoxelModels.mesh(k).get_aabb().end.y
		assert_true(absf(top - h) < 1e-4, "%s height %f matches mesh top %f" % [k, h, top])


func test_units_team_coloured() -> void:
	for k in PLAYER_UNITS:
		var r := VoxelMesher.team_face_ratio(VoxelModels.grid(k))
		assert_true(r >= 0.25, "%s team ratio %f" % [k, r])
	for k in GUARDS:
		var r := VoxelMesher.team_face_ratio(VoxelModels.grid(k))
		assert_true(r >= 0.15, "%s team ratio %f" % [k, r])


## Models face -Z (grid z index 0): the forward feature sits in the front layer
## and mostly in the front half; the scavenger's backpack sits in the back half.
func test_faces_minus_z() -> void:
	for k in FRONT_MARKER:
		var g := VoxelModels.grid(k)
		var c: Color = FRONT_MARKER[k]
		assert_true(_min_z_colours(g).has(c), "%s front layer holds its forward feature" % k)
		var n := _marker_counts(g, c)
		assert_true(n.x > n.y, "%s forward feature in front half (front %d back %d)" % [k, n.x, n.y])
	var pack := _marker_counts(VoxelModels.grid("scavenger"), Palette.RUST)
	assert_true(pack.y > pack.x, "scavenger backpack behind (front %d back %d)" % [pack.x, pack.y])


func test_unknown_type() -> void:
	assert_false(VoxelModels.has_model("nonexistent"))
	assert_true(VoxelModels.grid("nonexistent") == null)
	assert_true(VoxelModels.mesh("nonexistent") == null)
	assert_eq(VoxelModels.height("nonexistent"), EntityView.UNIT_BAR_TOP)


func test_unknown_type_fallback() -> void:
	var ev := EntityView.new()
	assert_true(ev._mesh("nonexistent") != null)
	assert_true(ev._mesh("militia") != null)
	ev.free()


func test_top_height_uses_voxel_model() -> void:
	var ev := EntityView.new()
	var e := Entity.new()
	e.type = "militia"
	e.kind = "unit"
	assert_true(absf(ev.top_height(e) - VoxelModels.height("militia")) < 1e-6)
	ev.free()


const PLAYER_BUILDINGS := ["hub", "shelter", "farm", "scrapyard", "fuel_depot", "barracks", "watchtower",
		"wall", "workshop"]
const PROPS := ["grass_tuft", "flowers", "pebbles", "debris", "reeds", "ruin_wall_a", "ruin_wall_b",
		"ruin_slab", "ruin_pillar"]


func test_all_buildings_have_models() -> void:
	for k in Defs.BUILDINGS.keys() + ["site"]:
		assert_true(VoxelModels.has_model(k), "model for %s" % k)
		assert_true(BuildingModels.build(k) != null, "grid for %s" % k)
		assert_true(VoxelModels.mesh(k) != null, "mesh for %s" % k)


func test_all_resources_have_models() -> void:
	for k in Defs.RESOURCE_NODES.keys() + PROPS:
		assert_true(VoxelModels.has_model(k), "model for %s" % k)
		var g := NatureModels.build(k)
		assert_true(g != null, "grid for %s" % k)
		if g != null:
			assert_true(g.size.x <= 16 and g.size.z <= 16, "%s fits one tile (%s)" % [k, g.size])
			assert_true(g.count() > 0, "%s has voxels" % k)


func test_buildings_fit_footprint() -> void:
	var tower := VoxelModels.height("watchtower")
	for k in Defs.BUILDINGS:
		var g := VoxelModels.grid(k)
		var lim: int = Defs.BUILDINGS[k]["size"] * 16
		assert_true(g.size.x <= lim and g.size.z <= lim, "%s grid %s within %d" % [k, g.size, lim])
		var h := VoxelModels.height(k)
		assert_true(h > 0.2 and h <= 4.5, "%s height %f" % [k, h])
		if k in PLAYER_BUILDINGS and k != "watchtower":
			assert_true(h < tower, "%s (%f) lower than the watchtower (%f)" % [k, h, tower])


func test_player_buildings_team_coloured() -> void:
	for k in PLAYER_BUILDINGS:
		var r := VoxelMesher.team_face_ratio(VoxelModels.grid(k))
		var need := 0.10 if k in ["wall", "farm"] else 0.25
		assert_true(r >= need, "%s team ratio %f" % [k, r])
	for k in Defs.ENCLAVE_TYPES:
		var r := VoxelMesher.team_face_ratio(VoxelModels.grid(k))
		assert_true(r >= 0.15, "%s team ratio %f" % [k, r])


func test_reveal_height_progress() -> void:
	var ev := EntityView.new()
	var e := Entity.new()
	e.type = "barracks"
	e.kind = "building"
	e.footprint = 3
	e.complete = false
	var bt: int = Defs.building_def("barracks")["build_ticks"]
	e.progress = bt / 2
	var full := VoxelModels.height("barracks")
	assert_true(absf(ev.reveal_height(e) - EntityView.scaffold_scale(e) * full) < 1e-5, "half built")
	assert_true(absf(ev.reveal_height(e) - 0.5 * full) < 0.01, "about half the model")
	e.progress = 0
	assert_true(absf(ev.reveal_height(e) - EntityView.SCAFFOLD_MIN_SCALE * full) < 1e-5, "just placed")
	e.complete = true
	assert_true(ev.reveal_height(e) >= 100.0, "complete shows everything")
	ev.free()


## Incomplete buildings keep their full-size mesh (no y-scaling) and use the
## shared per-team reveal material with a per-instance reveal height.
func test_incomplete_building_uses_reveal_material() -> void:
	var ev := EntityView.new()
	var e := Entity.new()
	e.id = 7
	e.type = "barracks"
	e.kind = "building"
	e.owner = 0
	e.footprint = 3
	e.complete = false
	e.progress = Defs.building_def("barracks")["build_ticks"] / 2
	var mi := ev._create(e)
	ev._update_building(mi, e)
	assert_eq(mi.scale, Vector3.ONE)
	var mat := mi.material_override as ShaderMaterial
	assert_true(mat.shader.resource_path.ends_with("fogged_reveal.gdshader"), mat.shader.resource_path)
	var rh: float = mi.get_instance_shader_parameter("reveal_height")
	assert_true(absf(rh - ev.reveal_height(e)) < 1e-5, "instance reveal height %f" % rh)
	assert_true(ev.sites[7].visible)
	assert_eq(ev.sites[7].scale, Vector3(3, 1, 3))
	e.complete = true
	ev._update_building(mi, e)
	assert_false(ev.sites[7].visible)
	assert_false((mi.material_override as ShaderMaterial).shader.resource_path.ends_with("fogged_reveal.gdshader"))
	mi.free()
	ev.free()


## After warm_meshes every entity type is cached (not MapView's nature props): _mesh() builds nothing new
## and returns the same mesh; drawn heights match the model heights.
func test_warm_meshes_prebuilds_every_type() -> void:
	var ev := EntityView.new()
	ev.warm_meshes()
	var n := ev._meshes.size()
	for k in EntityView.warm_types():
		assert_true(ev._meshes.has(k), "%s cached" % k)
		var m: Mesh = ev._meshes.get(k)
		assert_true(ev._mesh(k) == m, "%s is a cache hit" % k)
	assert_eq(ev._meshes.size(), n)
	for k in NatureModels.PROPS:
		assert_false(ev._meshes.has(k), "%s (MapView prop) not warmed" % k)
	assert_true(ev._meshes.has("site") and ev._meshes.has("scrap_heap"), "site and resources warmed")
	for k in ["hub", "militia", "watchtower"]:
		assert_true(absf(ev._heights[k] - VoxelModels.height(k)) < 1e-4, "%s height" % k)
	ev.free()


## Reveal height is pushed to the instance only when it changes.
func test_reveal_param_sent_on_change_only() -> void:
	var ev := EntityView.new()
	var e := Entity.new()
	e.id = 9
	e.type = "shelter"
	e.kind = "building"
	e.owner = 0
	e.footprint = 2
	e.complete = false
	e.progress = 100
	var mi := ev._create(e)
	ev._update_building(mi, e)
	var first: float = mi.get_instance_shader_parameter("reveal_height")
	mi.set_instance_shader_parameter("reveal_height", -5.0)  # marker
	ev._update_building(mi, e)
	assert_eq(mi.get_instance_shader_parameter("reveal_height"), -5.0)
	e.progress = 200
	ev._update_building(mi, e)
	var second: float = mi.get_instance_shader_parameter("reveal_height")
	assert_true(second > first, "progress raises the reveal (%f > %f)" % [second, first])
	mi.free()
	ev.free()


## No view script references the old placeholder meshes (deleted in plan 6).
func test_no_placeholder_refs() -> void:
	var files := _gd_files("res://view")
	assert_true(files.size() > 10, "scanned view scripts")
	for path in files:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.contains("PlaceholderMeshes"), "%s references PlaceholderMeshes" % path)
	assert_false(FileAccess.file_exists("res://view/placeholder_meshes.gd"), "placeholder_meshes.gd deleted")


func _gd_files(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_gd_files(dir.path_join(d)))
	return out


## Unknown types fall back to a small team-coloured voxel cube.
func test_fallback_grid() -> void:
	var g := VoxelModels.fallback_grid()
	assert_true(g != null)
	assert_eq(g.get_v(Vector3i(0, 0, 0)), Palette.team())
	assert_true(VoxelModels.fallback_mesh() != null)


## The selection ring is a thin bright ring plus a soft translucent inner fill.
func test_selection_ring_has_inner_fill() -> void:
	var ev := EntityView.new()
	var e := Entity.new()
	e.id = 3
	e.type = "militia"
	e.kind = "unit"
	e.owner = 0
	var mi := ev._create(e)
	ev.nodes[3] = mi
	ev.add_child(mi)
	ev.set_selected([3])
	var ring: MeshInstance3D = ev.rings[3]
	assert_true(ring.mesh == ev.ring_mesh())
	var fill := ring.get_node_or_null("Fill") as MeshInstance3D
	assert_true(fill != null, "inner fill")
	var mat := fill.material_override as BaseMaterial3D
	assert_true(mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED, "fill is translucent")
	ev.free()
