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


static func train(player: int, building_id: int, unit_type: String) -> Dictionary:
	return {"type": "train", "player": player, "building": building_id, "unit": unit_type}


static func cancel(player: int, building_id: int) -> Dictionary:
	return {"type": "cancel", "player": player, "building": building_id}


static func research(player: int, building_id: int, research_id: String) -> Dictionary:
	return {"type": "research", "player": player, "building": building_id, "research": research_id}


static func rally(player: int, building_id: int, tile: Vector2i) -> Dictionary:
	return {"type": "rally", "player": player, "building": building_id, "tile": tile}


static func attack(player: int, unit_ids: Array, target_id: int) -> Dictionary:
	return {"type": "attack", "player": player, "units": unit_ids, "target": target_id}


static func attack_move(player: int, unit_ids: Array, tile: Vector2i) -> Dictionary:
	return {"type": "attack_move", "player": player, "units": unit_ids, "tile": tile}


static func rail(player: int, unit_ids: Array, station_id: int) -> Dictionary:
	return {"type": "rail", "player": player, "units": unit_ids, "station": station_id}
