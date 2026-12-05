class_name VoxelMesher
extends RefCounted
## Greedy voxel mesher with baked per-vertex ambient occlusion.
## Grid axes map straight to mesh axes (z index 0 = lowest z = the -Z front),
## then the grid's origin is added. Vertex colour rgb is multiplied by
## face shade * AO; alpha (team-part flag) is left untouched.

const VOXEL := 1.0 / 16.0
const AO_LEVELS: Array[float] = [0.55, 0.72, 0.87, 1.0]
## Face shade by direction index: +X, -X, +Y, -Y, +Z, -Z.
const FACE_SHADE: Array[float] = [0.86, 0.86, 1.0, 0.6, 0.92, 0.92]


static func _solid(g: VoxelGrid, p: Vector3i) -> int:
	return 1 if g.get_v(p) != null else 0


static func _dir_vec(d: int, s: int) -> Vector3i:
	var v := Vector3i.ZERO
	v[d] = s
	return v


## Packed AO codes (2 bits per corner) for the face of voxel p in direction (d, s).
## Corner order: (u-,v-), (u+,v-), (u+,v+), (u-,v+) with u = (d+1)%3, v = (d+2)%3.
static func _ao_code(g: VoxelGrid, p: Vector3i, d: int, s: int) -> int:
	var eu := _dir_vec((d + 1) % 3, 1)
	var ev := _dir_vec((d + 2) % 3, 1)
	var n := p + _dir_vec(d, s)
	var um := _solid(g, n - eu)
	var up := _solid(g, n + eu)
	var vm := _solid(g, n - ev)
	var vp := _solid(g, n + ev)
	return _corner_ao(um, vm, _solid(g, n - eu - ev)) \
			| (_corner_ao(up, vm, _solid(g, n + eu - ev)) << 2) \
			| (_corner_ao(up, vp, _solid(g, n + eu + ev)) << 4) \
			| (_corner_ao(um, vp, _solid(g, n - eu + ev)) << 6)


## AO level of one corner from its two side neighbours and the diagonal one.
static func _corner_ao(s1: int, s2: int, diag: int) -> int:
	return 0 if s1 + s2 == 2 else 3 - (s1 + s2 + diag)


static func face_count(g: VoxelGrid) -> int:
	var n := 0
	for z in g.size.z:
		for y in g.size.y:
			for x in g.size.x:
				var p := Vector3i(x, y, z)
				if g.get_v(p) == null:
					continue
				for d in 3:
					for s in [-1, 1]:
						if g.get_v(p + _dir_vec(d, s)) == null:
							n += 1
	return n


## Fraction of visible faces belonging to team parts (alpha > 0.5); 0 if none.
## Downward faces of the bottom layer sit on the ground and are never seen, so
## they are not counted.
static func team_face_ratio(g: VoxelGrid) -> float:
	var total := 0
	var team := 0
	for z in g.size.z:
		for y in g.size.y:
			for x in g.size.x:
				var p := Vector3i(x, y, z)
				var c: Variant = g.get_v(p)
				if c == null:
					continue
				for d in 3:
					for s in [-1, 1]:
						if d == 1 and s < 0 and y == 0:
							continue
						if g.get_v(p + _dir_vec(d, s)) == null:
							total += 1
							if (c as Color).a > 0.5:
								team += 1
	return 0.0 if total == 0 else float(team) / float(total)


static func mesh(g: VoxelGrid, voxel: float = VOXEL) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var sz := g.size
	# Flat cell access (same module as VoxelGrid; its layout is z-major, then y, then x).
	var cells: Array = g._cells
	var stride := Vector3i(1, sz.x, sz.x * sz.y)
	for d in 3:
		var ud := (d + 1) % 3
		var vd := (d + 2) % 3
		var nu: int = sz[ud]
		var nv: int = sz[vd]
		var su: int = stride[ud]
		var sv: int = stride[vd]
		for s in [-1, 1]:
			var dir_i := d * 2 + (0 if s > 0 else 1)
			var nb_off: int = s * stride[d]
			for layer in sz[d]:
				# Build the mask for this slice.
				var mcol: Array = []
				var mao := PackedInt32Array()
				mcol.resize(nu * nv)
				mao.resize(nu * nv)
				var any := false
				var nb_inside: bool = layer + s >= 0 and layer + s < sz[d]
				var base_l: int = layer * stride[d]
				for j in nv:
					var row: int = base_l + j * sv
					for i in nu:
						var ci: int = row + i * su
						var c: Variant = cells[ci]
						if c != null and (not nb_inside or cells[ci + nb_off] == null):
							var p := Vector3i.ZERO
							p[d] = layer
							p[ud] = i
							p[vd] = j
							mcol[j * nu + i] = c
							mao[j * nu + i] = _ao_code(g, p, d, s)
							any = true
				if not any:
					continue
				# Greedy merge on (colour, ao code).
				var used := PackedByteArray()
				used.resize(nu * nv)
				for j in nv:
					for i in nu:
						var m := j * nu + i
						if used[m] == 1 or mcol[m] == null:
							continue
						var col: Color = mcol[m]
						var code := mao[m]
						var w := 1
						while i + w < nu and used[m + w] == 0 and mcol[m + w] != null \
								and mao[m + w] == code and (mcol[m + w] as Color) == col:
							w += 1
						var h := 1
						var grow := true
						while j + h < nv and grow:
							for k in w:
								var mm := (j + h) * nu + i + k
								if used[mm] == 1 or mcol[mm] == null or mao[mm] != code \
										or (mcol[mm] as Color) != col:
									grow = false
									break
							if grow:
								h += 1
						for jj in h:
							for ii in w:
								used[(j + jj) * nu + i + ii] = 1
						_emit_quad(g, voxel, d, s, dir_i, layer, i, j, w, h, col, code,
								verts, norms, cols, idx)
	var m := ArrayMesh.new()
	if verts.is_empty():
		return m
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _emit_quad(g: VoxelGrid, voxel: float, d: int, s: int, dir_i: int, layer: int,
		i: int, j: int, w: int, h: int, col: Color, code: int,
		verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray,
		idx: PackedInt32Array) -> void:
	var ud := (d + 1) % 3
	var vd := (d + 2) % 3
	var plane := layer + (1 if s > 0 else 0)
	var base := verts.size()
	var ao: Array[int] = []
	var us := [i, i + w, i + w, i]
	var vs := [j, j, j + h, j + h]
	for k in 4:
		var gp := Vector3.ZERO
		gp[d] = plane
		gp[ud] = us[k]
		gp[vd] = vs[k]
		# grid space -> mesh space (z index 0 = lowest z = front, -Z side)
		verts.append(gp * voxel + g.origin)
		var a := (code >> (2 * k)) & 3
		ao.append(a)
		var b: float = AO_LEVELS[a] * FACE_SHADE[dir_i]
		cols.append(Color(col.r * b, col.g * b, col.b * b, col.a))
	var nrm := Vector3.ZERO
	nrm[d] = float(s)
	for k in 4:
		norms.append(nrm)
	# Godot front faces are clockwise: (b-a)x(c-a) must oppose the normal.
	var rev := (verts[base + 1] - verts[base]).cross(verts[base + 2] - verts[base]).dot(nrm) > 0.0
	var tris: Array
	if ao[0] + ao[2] < ao[1] + ao[3]:
		tris = [[1, 2, 3], [1, 3, 0]]
	else:
		tris = [[0, 1, 2], [0, 2, 3]]
	for t in tris:
		if rev:
			t = [t[0], t[2], t[1]]
		for k in 3:
			idx.append(base + t[k])
