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
