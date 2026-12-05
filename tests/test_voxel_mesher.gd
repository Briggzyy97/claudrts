extends TestCase

const V := VoxelMesher.VOXEL


func _one(c: Color = Palette.CONCRETE) -> VoxelGrid:
	var g := VoxelGrid.new(1, 1, 1)
	g.set_v(Vector3i(0, 0, 0), c)
	return g


func _arrays(m: ArrayMesh) -> Array:
	return m.surface_get_arrays(0)


func test_single_voxel_six_faces() -> void:
	var g := _one()
	assert_eq(VoxelMesher.face_count(g), 6)
	var aabb := VoxelMesher.mesh(g).get_aabb()
	assert_true(aabb.size.is_equal_approx(Vector3(V, V, V)), "aabb size %s" % aabb.size)
	assert_true(absf(aabb.position.y) < 1e-6, "base at y 0")


func test_adjacent_cull() -> void:
	var g := VoxelGrid.new(2, 1, 1)
	g.fill(Vector3i(0, 0, 0), Vector3i(1, 0, 0), Palette.CONCRETE)
	assert_eq(VoxelMesher.face_count(g), 10)


func test_greedy_merge() -> void:
	var g := VoxelGrid.new(4, 1, 4)
	g.fill(Vector3i(0, 0, 0), Vector3i(3, 0, 3), Palette.CONCRETE)
	var m := VoxelMesher.mesh(g)
	var arr := _arrays(m)
	assert_eq((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), 36)
	assert_eq((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 24)


func test_no_merge_across_colours() -> void:
	var g := VoxelGrid.new(2, 1, 1)
	g.set_v(Vector3i(0, 0, 0), Palette.CONCRETE)
	g.set_v(Vector3i(1, 0, 0), Palette.RUST)
	var arr := _arrays(VoxelMesher.mesh(g))
	assert_true((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 36)


func test_team_alpha_preserved() -> void:
	var arr := _arrays(VoxelMesher.mesh(_one(Palette.team(0.7))))
	for c in (arr[Mesh.ARRAY_COLOR] as PackedColorArray):
		assert_eq(c.a, 1.0)
	arr = _arrays(VoxelMesher.mesh(_one(Palette.RUST)))
	for c in (arr[Mesh.ARRAY_COLOR] as PackedColorArray):
		assert_eq(c.a, 0.0)


func test_ao_darkens_inner_corner() -> void:
	var g := VoxelGrid.new(2, 2, 1)
	g.fill(Vector3i(0, 0, 0), Vector3i(1, 0, 0), Palette.CONCRETE)  # floor
	g.set_v(Vector3i(0, 1, 0), Palette.CONCRETE)  # wall on the left
	var arr := _arrays(VoxelMesher.mesh(g))
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var inner := -1.0
	var outer := -1.0
	for i in vs.size():
		if ns[i].y > 0.5 and absf(vs[i].y - V) < 1e-5:
			var s := cs[i].r + cs[i].g + cs[i].b
			if absf(vs[i].x) < 1e-5:
				inner = s
			elif absf(vs[i].x - V) < 1e-5:
				outer = s
	assert_true(inner > 0.0 and outer > 0.0, "found both vertices")
	assert_true(inner < outer, "inner %s < outer %s" % [inner, outer])


func test_origin_centres() -> void:
	var g := VoxelGrid.new(16, 8, 16)
	g.fill(Vector3i(0, 0, 0), Vector3i(15, 7, 15), Palette.CONCRETE)
	var aabb := VoxelMesher.mesh(g).get_aabb()
	assert_true(absf(aabb.position.x + aabb.size.x * 0.5) < 1e-4)
	assert_true(absf(aabb.position.z + aabb.size.z * 0.5) < 1e-4)
	assert_true(absf(aabb.position.y) < 1e-4)
	assert_true(absf(aabb.size.x - 1.0) < 1e-4)


func test_front_is_negative_z() -> void:
	var g := VoxelGrid.new(1, 1, 2)
	g.set_v(Vector3i(0, 0, 0), Palette.CONCRETE)  # front voxel only
	var aabb := VoxelMesher.mesh(g).get_aabb()
	assert_true(aabb.position.z < -1e-6 and absf(aabb.end.z) < 1e-5, "front voxel sits at -Z")


func test_winding_matches_normals() -> void:
	# Godot front faces are clockwise: (b-a)x(c-a) must oppose the normal.
	var g := VoxelGrid.new(2, 2, 2)
	g.fill(Vector3i(0, 0, 0), Vector3i(1, 0, 1), Palette.CONCRETE)
	g.set_v(Vector3i(0, 1, 0), Palette.RUST)
	var arr := _arrays(VoxelMesher.mesh(g))
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for t in idx.size() / 3:
		var a := vs[idx[t * 3]]
		var b := vs[idx[t * 3 + 1]]
		var c := vs[idx[t * 3 + 2]]
		assert_true((b - a).cross(c - a).dot(ns[idx[t * 3]]) < 0.0, "triangle %d winding" % t)


func test_grid_ops() -> void:
	var g := VoxelGrid.new(4, 4, 4)
	g.line(Vector3i(0, 0, 0), Vector3i(3, 3, 3), Palette.WOOD)
	assert_eq(g.count(), 4)
	g.clear(Vector3i(0, 0, 0), Vector3i(3, 3, 3))
	assert_eq(g.count(), 0)
	assert_true(g.get_v(Vector3i(9, 9, 9)) == null)
	g.set_v(Vector3i(9, 9, 9), Palette.WOOD)  # out of range ignored
	g.set_v(Vector3i(0, 1, 2), Palette.WOOD)
	g.mirror_x()
	assert_eq(g.count(), 2)
	assert_true(g.get_v(Vector3i(3, 1, 2)) == Palette.WOOD)


func test_team_ratio() -> void:
	var g := VoxelGrid.new(2, 1, 1)
	g.set_v(Vector3i(0, 0, 0), Palette.team(0.9))
	g.set_v(Vector3i(1, 0, 0), Palette.RUST)
	var r := VoxelMesher.team_face_ratio(g)
	assert_true(r > 0.4 and r < 0.6, "ratio %s" % r)


## Downward faces of the ground layer (y 0) are never seen and are not counted;
## downward faces higher up (overhangs) are.
func test_team_ratio_ignores_ground_undersides() -> void:
	var g := VoxelGrid.new(1, 2, 1)
	g.set_v(Vector3i(0, 0, 0), Palette.RUST)
	g.set_v(Vector3i(0, 1, 0), Palette.team())
	assert_true(absf(VoxelMesher.team_face_ratio(g) - 5.0 / 9.0) < 1e-6, "stacked %f" % VoxelMesher.team_face_ratio(g))
	var h := VoxelGrid.new(1, 3, 1)
	h.set_v(Vector3i(0, 0, 0), Palette.RUST)
	h.set_v(Vector3i(0, 2, 0), Palette.team())
	assert_true(absf(VoxelMesher.team_face_ratio(h) - 6.0 / 11.0) < 1e-6, "overhang %f" % VoxelMesher.team_face_ratio(h))
