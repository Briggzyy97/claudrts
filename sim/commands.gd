class_name Commands
extends RefCounted


static func move(player: int, unit_ids: Array, tile: Vector2i) -> Dictionary:
	return {"type": "move", "player": player, "units": unit_ids, "tile": tile}


static func gather(player: int, unit_ids: Array, resource_id: int) -> Dictionary:
	return {"type": "gather", "player": player, "units": unit_ids, "target": resource_id}


static func stop(player: int, unit_ids: Array) -> Dictionary:
	return {"type": "stop", "player": player, "units": unit_ids}


static func build(player: int, unit_ids: Array, type: String, tile: Vector2i) -> Dictionary:
	return {"type": "build", "player": player, "units": unit_ids, "building": type, "tile": tile}


static func assist(player: int, unit_ids: Array, building_id: int) -> Dictionary:
	return {"type": "assist", "player": player, "units": unit_ids, "target": building_id}
