class_name VoxelModels
extends RefCounted
## Registry of code-authored voxel models by entity type. Builds fresh grids and
## meshes on every call (no caching here; EntityView caches meshes and heights).
## A new model set adds its branch in grid() and its TYPES in has_model().


static func grid(type: String) -> VoxelGrid:
	if UnitModels.TYPES.has(type):
		return UnitModels.build(type)
	if BuildingModels.TYPES.has(type):
		return BuildingModels.build(type)
	if NatureModels.TYPES.has(type):
		return NatureModels.build(type)
	return null


## Every type with a voxel model.
static func types() -> Array:
	return UnitModels.TYPES + BuildingModels.TYPES + NatureModels.TYPES


static func has_model(type: String) -> bool:
	return UnitModels.TYPES.has(type) or BuildingModels.TYPES.has(type) or NatureModels.TYPES.has(type)


## Fresh mesh for the type, or null when there is no voxel model.
static func mesh(type: String) -> Mesh:
	var g := grid(type)
	return null if g == null else VoxelMesher.mesh(g)


## Top of the model in metres (its mesh AABB top); UNIT_BAR_TOP when unknown.
static func height(type: String) -> float:
	var g := grid(type)
	if g == null:
		return EntityView.UNIT_BAR_TOP
	for y in range(g.size.y - 1, -1, -1):
		for z in g.size.z:
			for x in g.size.x:
				if g.get_v(Vector3i(x, y, z)) != null:
					return g.origin.y + (y + 1) * VoxelMesher.VOXEL
	return EntityView.UNIT_BAR_TOP
