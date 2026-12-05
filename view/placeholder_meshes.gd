class_name PlaceholderMeshes
extends RefCounted
## Chunky box-built placeholder meshes (until the voxel art of plan 5).
## Every mesh has its base at y = 0, is centred on the entity, faces -Z, and
## carries vertex colours: alpha 1 = "team part" (tinted by the material's
## team_color, rgb acts as a shade), alpha 0 = fixed colour.

const CONCRETE := Color("#8f8b82")
const DARK := Color("#3a3a3e")
const RUST := Color("#8c5a3c")
const SOIL := Color("#6b4a2e")
const CROP := Color("#6aa83e")
const WOOD := Color("#6d4c32")
const METAL := Color("#4a4d52")

## Top of each mesh (metres), used to place health bars.
const HEIGHTS := {
	"hub": 2.95, "shelter": 0.95, "farm": 0.45, "scrapyard": 1.1, "fuel_depot": 1.45,
	"barracks": 2.05, "watchtower": 3.25, "wall": 0.85,
	"workshop": 2.15, "scavenger": 1.0, "militia": 1.1, "crossbow": 1.0,
}

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()


static func team(shade: float = 1.0) -> Color:
	return Color(shade, shade, shade, 1.0)


static func plain(c: Color) -> Color:
	return Color(c.r, c.g, c.b, 0.0)


func box(center: Vector3, size: Vector3, col: Color) -> void:
	var b := BoxMesh.new()
	b.size = size
	prim(b, Transform3D(Basis(), center), col)


func prim(p: PrimitiveMesh, xform: Transform3D, col: Color) -> void:
	var arr := p.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var base := _v.size()
	var nb := xform.basis.inverse().transposed()
	for k in verts.size():
		_v.append(xform * verts[k])
		_n.append((nb * norms[k]).normalized())
		_c.append(col)
	for k in idx.size():
		_i.append(base + idx[k])


func commit() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_INDEX] = _i
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _capsule(radius: float, height: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = height
	c.radial_segments = 10
	c.rings = 3
	return c


static func _cylinder(radius: float, height: float, sides: int = 10) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	return c


static func _at(p: Vector3) -> Transform3D:
	return Transform3D(Basis(), p)


## Mesh for an entity type (building, unit or resource); null if unknown.
static func build(type: String) -> Mesh:
	var m := PlaceholderMeshes.new()
	match type:
		# --- units -------------------------------------------------------
		"scavenger":
			m.prim(_capsule(0.27, 0.92), _at(Vector3(0, 0.46, 0)), team())
			m.box(Vector3(0, 0.5, 0.24), Vector3(0.3, 0.36, 0.18), plain(RUST))  # backpack
			m.box(Vector3(0, 0.98, 0), Vector3(0.36, 0.08, 0.36), team(0.65))  # cap
		"militia":
			m.prim(_capsule(0.3, 1.0), _at(Vector3(0, 0.5, 0)), team())
			m.box(Vector3(0, 0.96, 0), Vector3(0.48, 0.2, 0.48), team(0.55))  # helmet
			m.box(Vector3(0.26, 0.5, -0.12), Vector3(0.12, 0.28, 0.3), team(0.7))  # shield arm
			m.box(Vector3(-0.3, 0.6, -0.2), Vector3(0.12, 0.12, 0.55), plain(METAL))  # short weapon
		"crossbow":
			m.prim(_capsule(0.26, 0.94), _at(Vector3(0, 0.47, 0)), team())
			m.box(Vector3(0, 0.92, 0.02), Vector3(0.4, 0.14, 0.44), team(0.6))  # hood
			m.box(Vector3(-0.27, 0.62, -0.32), Vector3(0.07, 0.07, 1.0), plain(WOOD))  # long stock
			m.box(Vector3(-0.27, 0.64, -0.74), Vector3(0.66, 0.05, 0.06), plain(METAL))  # bow
		# --- buildings ---------------------------------------------------
		"hub":
			m.box(Vector3(0, 0.05, 0), Vector3(2.95, 0.1, 2.95), plain(CONCRETE))
			m.box(Vector3(0, 0.65, 0), Vector3(2.6, 1.2, 2.6), team(0.95))
			m.box(Vector3(0, 1.7, 0), Vector3(1.7, 0.9, 1.7), team(0.75))
			m.box(Vector3(0, 2.2, 0), Vector3(1.9, 0.12, 1.9), plain(DARK))
			m.box(Vector3(0.55, 2.6, 0.55), Vector3(0.08, 0.7, 0.08), plain(METAL))  # antenna
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					m.box(Vector3(1.25 * sx, 0.75, 1.25 * sz), Vector3(0.36, 1.5, 0.36), plain(CONCRETE))
			m.box(Vector3(0, 0.45, 1.31), Vector3(0.8, 0.8, 0.04), plain(DARK))  # gate
		"shelter":
			m.box(Vector3(0, 0.05, 0), Vector3(1.9, 0.1, 1.9), plain(CONCRETE))
			m.box(Vector3(0, 0.45, 0), Vector3(1.55, 0.7, 1.55), team(0.95))
			m.box(Vector3(0, 0.87, 0), Vector3(1.8, 0.14, 1.8), plain(DARK))
			m.box(Vector3(0, 0.33, 0.79), Vector3(0.42, 0.46, 0.04), plain(DARK))  # door
		"farm":
			m.box(Vector3(0, 0.06, 0), Vector3(1.9, 0.12, 1.9), plain(SOIL))
			for z in [-0.6, -0.2, 0.2, 0.6]:
				m.box(Vector3(0, 0.2, z), Vector3(1.55, 0.18, 0.22), plain(CROP))
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					m.box(Vector3(0.88 * sx, 0.22, 0.88 * sz), Vector3(0.12, 0.44, 0.12), team())
		"scrapyard":
			m.box(Vector3(0, 0.05, 0), Vector3(1.9, 0.1, 1.9), plain(CONCRETE))
			m.box(Vector3(-0.45, 0.55, 0), Vector3(0.9, 0.9, 1.7), team(0.95))
			m.box(Vector3(-0.45, 1.04, 0), Vector3(1.0, 0.1, 1.8), plain(DARK))
			var heap := PrismMesh.new()
			heap.size = Vector3(0.85, 0.7, 1.4)
			m.prim(heap, _at(Vector3(0.48, 0.45, 0.05)), plain(RUST))
			m.box(Vector3(0.6, 0.25, -0.65), Vector3(0.32, 0.3, 0.3), plain(METAL))
			m.box(Vector3(0.35, 0.2, 0.72), Vector3(0.3, 0.22, 0.26), plain(RUST.darkened(0.25)))
		"fuel_depot":
			m.box(Vector3(0, 0.05, 0), Vector3(1.9, 0.1, 1.9), plain(CONCRETE))
			m.prim(_cylinder(0.62, 1.2), _at(Vector3(-0.2, 0.7, -0.1)), team(0.95))
			m.prim(_cylinder(0.65, 0.1), _at(Vector3(-0.2, 0.45, -0.1)), plain(DARK))
			m.prim(_cylinder(0.65, 0.1), _at(Vector3(-0.2, 1.0, -0.1)), plain(DARK))
			m.prim(_cylinder(0.5, 0.08), _at(Vector3(-0.2, 1.34, -0.1)), plain(METAL))
			m.prim(_cylinder(0.24, 0.7), _at(Vector3(0.62, 0.45, 0.58)), team(0.7))
			m.box(Vector3(0.3, 0.25, 0.3), Vector3(0.1, 0.1, 0.8), plain(METAL))  # pipe
		"barracks":
			m.box(Vector3(0, 0.05, 0), Vector3(2.9, 0.1, 2.9), plain(CONCRETE))
			m.box(Vector3(0, 0.7, 0), Vector3(2.6, 1.2, 2.2), team(0.95))
			var roof := PrismMesh.new()
			roof.size = Vector3(2.85, 0.75, 2.45)
			m.prim(roof, _at(Vector3(0, 1.67, 0)), plain(DARK))
			m.box(Vector3(0, 0.5, 1.11), Vector3(0.75, 0.8, 0.04), plain(DARK))  # door
			m.box(Vector3(1.2, 1.2, 1.25), Vector3(0.06, 1.7, 0.06), plain(METAL))  # flag pole
			m.box(Vector3(0.95, 1.85, 1.25), Vector3(0.5, 0.32, 0.04), team(1.1))  # flag
		"watchtower":
			m.box(Vector3(0, 0.12, 0), Vector3(0.9, 0.24, 0.9), plain(CONCRETE))
			m.box(Vector3(0, 1.35, 0), Vector3(0.42, 2.3, 0.42), team(0.9))
			m.box(Vector3(0, 2.55, 0), Vector3(0.88, 0.14, 0.88), plain(WOOD))
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					m.box(Vector3(0.38 * sx, 2.83, 0.38 * sz), Vector3(0.08, 0.44, 0.08), plain(WOOD))
			m.box(Vector3(0, 3.1, 0), Vector3(0.98, 0.12, 0.98), team(0.75))
		"workshop":
			m.box(Vector3(0, 0.05, 0), Vector3(1.9, 0.1, 1.9), plain(CONCRETE))
			m.box(Vector3(-0.18, 0.5, 0.05), Vector3(1.3, 0.8, 1.5), team(0.95))  # main hall
			for i in 3:  # sawtooth roof
				var tooth := PrismMesh.new()
				tooth.left_to_right = 0.0
				tooth.size = Vector3(0.5, 0.3, 1.6)
				m.prim(tooth, _at(Vector3(-0.66 + 0.48 * i, 1.05, 0.05)), plain(DARK))
			m.box(Vector3(0.68, 0.33, 0.25), Vector3(0.42, 0.46, 1.0), team(0.7))  # annex
			m.box(Vector3(0.68, 0.58, 0.25), Vector3(0.48, 0.06, 1.06), plain(DARK))
			m.box(Vector3(-0.18, 0.36, 0.81), Vector3(0.62, 0.56, 0.04), plain(DARK))  # bay door
			m.prim(_cylinder(0.15, 1.6), _at(Vector3(0.62, 1.3, -0.55)), plain(METAL))  # chimney
			m.prim(_cylinder(0.19, 0.12), _at(Vector3(0.62, 2.1, -0.55)), team(0.6))
			m.box(Vector3(0.62, 0.3, -0.55), Vector3(0.4, 0.5, 0.4), plain(RUST))  # furnace
		"wall":
			m.box(Vector3(0, 0.38, 0), Vector3(0.96, 0.76, 0.96), plain(CONCRETE))
			m.box(Vector3(0, 0.8, 0), Vector3(0.98, 0.1, 0.98), team())
		# --- resources (no team parts) ------------------------------------
		"food_crop":
			var s := SphereMesh.new()
			s.radius = 0.42
			s.height = 0.7
			s.radial_segments = 10
			s.rings = 5
			m.prim(s, _at(Vector3(0, 0.35, 0)), plain(Color("#4caf3a")))
		"scrap_heap":
			var p := PrismMesh.new()
			p.size = Vector3(0.9, 0.6, 0.9)
			m.prim(p, _at(Vector3(0, 0.3, 0)), plain(Color("#8b4a2b")))
			m.box(Vector3(0.3, 0.12, 0.28), Vector3(0.26, 0.24, 0.22), plain(METAL))
		"fuel_well":
			var cy := CylinderMesh.new()
			cy.top_radius = 0.32
			cy.bottom_radius = 0.38
			cy.height = 0.9
			cy.radial_segments = 10
			m.prim(cy, _at(Vector3(0, 0.45, 0)), plain(Color("#161616")))
		"tech_cache":
			m.box(Vector3(0, 0.275, 0), Vector3(0.7, 0.55, 0.7), plain(Color("#2fd8e0")))
		_:
			return null
	return m.commit()


## Construction-site frame: corner posts and low rails around a unit footprint
## (scaled by the building size), shown while a building is incomplete.
static func site_frame() -> Mesh:
	var m := PlaceholderMeshes.new()
	var h := 0.48
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			m.box(Vector3(h * sx, 0.3, h * sz), Vector3(0.05, 0.6, 0.05), team())
	for s in [-1.0, 1.0]:
		m.box(Vector3(0, 0.04, h * s), Vector3(1.0, 0.06, 0.04), team(0.8))
		m.box(Vector3(h * s, 0.04, 0), Vector3(0.04, 0.06, 1.0), team(0.8))
	return m.commit()
