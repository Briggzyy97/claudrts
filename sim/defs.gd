class_name Defs
extends RefCounted

const PATH_BUDGET := 16  # path computations per tick
const RESOURCES := ["food", "scrap", "fuel", "tech"]
const START_STOCK := {"food": 200, "scrap": 200, "fuel": 100, "tech": 0}
const RESOURCE_NODES := {
	"food_crop": {"res": "food", "amount": 150},
	"scrap_heap": {"res": "scrap", "amount": 300},
	"fuel_well": {"res": "fuel", "amount": 400},
	"tech_cache": {"res": "tech", "amount": 250},
}
const POP_MAX := 200
const QUEUE_MAX := 5
const VIS_INTERVAL := 4  # fog recomputed every 4 ticks
# ranges/distances in milli-tiles; cooldown/train/build in ticks; sight in tiles
const UNITS := {
	"scavenger": {"hp": 25, "speed": 60, "carry": 10, "gather_ticks": 40, "attack": 3, "range": 1500, "cooldown": 40,
				"armor": 0, "sight": 6, "cost": {"food": 50}, "train_ticks": 300, "pop": 1, "builder": true, "military": false},
	"militia": {"hp": 45, "speed": 54, "attack": 6, "range": 1500, "cooldown": 40, "armor": 1, "sight": 6,
				"cost": {"food": 60, "scrap": 20}, "train_ticks": 420, "pop": 1, "builder": false, "military": true},
	"crossbow": {"hp": 30, "speed": 54, "attack": 5, "range": 5000, "cooldown": 40, "armor": 0, "sight": 7,
				"cost": {"scrap": 25, "fuel": 40}, "train_ticks": 500, "pop": 1, "builder": false, "military": true},
}
const BUILDINGS := {
	"hub": {"hp": 2000, "size": 3, "armor": 1, "cost": {"scrap": 300, "fuel": 100}, "build_ticks": 1200, "pop": 5,
			"dropoff": ["food", "scrap", "fuel", "tech"], "trains": ["scavenger"], "sight": 8},
	"shelter": {"hp": 400, "size": 2, "armor": 0, "cost": {"scrap": 30}, "build_ticks": 300, "pop": 5, "sight": 3},
	"farm": {"hp": 300, "size": 2, "armor": 0, "cost": {"scrap": 60}, "build_ticks": 300, "food": 250, "sight": 2},
	"scrapyard": {"hp": 600, "size": 2, "armor": 0, "cost": {"scrap": 100}, "build_ticks": 400, "dropoff": ["scrap", "tech"], "sight": 4},
	"fuel_depot": {"hp": 600, "size": 2, "armor": 0, "cost": {"scrap": 100}, "build_ticks": 400, "dropoff": ["fuel"], "sight": 4},
	"barracks": {"hp": 1200, "size": 3, "armor": 1, "cost": {"scrap": 175}, "build_ticks": 800, "trains": ["militia", "crossbow"], "sight": 5},
	"watchtower": {"hp": 700, "size": 1, "armor": 1, "cost": {"scrap": 100, "fuel": 25}, "build_ticks": 500,
			"attack": 5, "range": 7000, "cooldown": 40, "sight": 10},
	"wall": {"hp": 900, "size": 1, "armor": 2, "cost": {"scrap": 5}, "build_ticks": 40, "sight": 1},
}


static func unit_def(type: String) -> Dictionary:
	return UNITS.get(type, {})


static func building_def(type: String) -> Dictionary:
	return BUILDINGS.get(type, {})


## Missing keys: pop 0, dropoff [], trains [], attack 0 (callers pass the default).
static func stat(def: Dictionary, key: String, default: Variant) -> Variant:
	return def.get(key, default)
