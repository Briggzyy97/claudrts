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
				"armor": 0, "sight": 6, "cost": {"food": 50}, "train_ticks": 300, "pop": 1, "builder": true, "military": false,
				"farm_harvest_pct": 0},
	"militia": {"hp": 45, "speed": 54, "attack": 6, "range": 1500, "cooldown": 40, "armor": 1, "sight": 6,
				"cost": {"food": 60, "scrap": 20}, "train_ticks": 420, "pop": 1, "builder": false, "military": true},
	"crossbow": {"hp": 30, "speed": 54, "attack": 5, "range": 5000, "cooldown": 40, "armor": 0, "sight": 7,
				"cost": {"scrap": 25, "fuel": 40}, "train_ticks": 500, "pop": 1, "builder": false, "military": true},
	"warden": {"hp": 60, "speed": 54, "attack": 7, "range": 1500, "cooldown": 40, "armor": 1, "sight": 7,
				"cost": {}, "train_ticks": 1, "pop": 0, "builder": false, "military": true},
	"sentinel": {"hp": 40, "speed": 54, "attack": 6, "range": 5000, "cooldown": 40, "armor": 0, "sight": 8,
				"cost": {}, "train_ticks": 1, "pop": 0, "builder": false, "military": true},
	"bone_rider": {"hp": 90, "speed": 90, "attack": 7, "range": 1500, "cooldown": 36, "armor": 1, "sight": 7,
				"cost": {"food": 80, "fuel": 40}, "train_ticks": 560, "pop": 1, "builder": false, "military": true},
	"war_rig": {"hp": 260, "speed": 36, "attack": 6, "siege": 24, "range": 1500, "cooldown": 60, "armor": 4, "sight": 6,
				"cost": {"scrap": 150, "fuel": 100, "tech": 25}, "train_ticks": 900, "pop": 1, "builder": false, "military": true},
}
const GUARD_RADIUS := 7  # guards engage player units within 7 tiles of the enclave centre
const GUARD_LEASH := 9  # guards never chase beyond 9 tiles from the centre; then walk home
const GUARD_MAX := 5
const RAIL_COOLDOWN := 1200
const RAIL_MAX_UNITS := 10
const RAIL_RANGE := 3  # units within 3 tiles (Chebyshev, footprint) of a station can board
const ENCLAVE_TYPES := ["rail_clan", "signal_keepers", "dam_wardens", "bone_riders", "foundry_children"]
const BUILDINGS := {
	"hub": {"hp": 2000, "size": 3, "armor": 1, "cost": {"scrap": 300, "fuel": 100}, "build_ticks": 1200, "pop": 5,
			"dropoff": ["food", "scrap", "fuel", "tech"], "trains": ["scavenger"], "sight": 8,
			"researches": ["salvage_tools", "pack_frames", "irrigation_ditches"]},
	"shelter": {"hp": 400, "size": 2, "armor": 0, "cost": {"scrap": 30}, "build_ticks": 300, "pop": 5, "sight": 3},
	"farm": {"hp": 300, "size": 2, "armor": 0, "cost": {"scrap": 60}, "build_ticks": 300, "food": 250, "sight": 2},
	"scrapyard": {"hp": 600, "size": 2, "armor": 0, "cost": {"scrap": 100}, "build_ticks": 400, "dropoff": ["scrap", "tech"], "sight": 4},
	"fuel_depot": {"hp": 600, "size": 2, "armor": 0, "cost": {"scrap": 100}, "build_ticks": 400, "dropoff": ["fuel"], "sight": 4},
	"barracks": {"hp": 1200, "size": 3, "armor": 1, "cost": {"scrap": 175}, "build_ticks": 800, "trains": ["militia", "crossbow"], "sight": 5},
	"watchtower": {"hp": 700, "size": 1, "armor": 1, "cost": {"scrap": 100, "fuel": 25}, "build_ticks": 500,
			"attack": 5, "range": 7000, "cooldown": 40, "sight": 10},
	"wall": {"hp": 900, "size": 1, "armor": 2, "cost": {"scrap": 5}, "build_ticks": 40, "sight": 1},
	"workshop": {"hp": 800, "size": 2, "armor": 0, "cost": {"scrap": 150}, "build_ticks": 600, "sight": 4,
			"researches": ["honed_edges", "scrap_plating", "heavy_plating", "tension_strings", "fortified_walls",
					"signal_lenses"]},
	"rail_clan": {"hp": 3000, "size": 3, "armor": 0, "cost": {}, "build_ticks": 1, "sight": 6,
			"dropoff": ["food", "scrap", "fuel", "tech"], "invulnerable": true, "enclave": true,
			"researches": ["trait_rail_clan"]},
	"signal_keepers": {"hp": 3000, "size": 3, "armor": 0, "cost": {}, "build_ticks": 1, "sight": 6,
			"dropoff": ["food", "scrap", "fuel", "tech"], "invulnerable": true, "enclave": true,
			"researches": ["trait_signal_keepers"]},
	"dam_wardens": {"hp": 3000, "size": 3, "armor": 0, "cost": {}, "build_ticks": 1, "sight": 6,
			"dropoff": ["food", "scrap", "fuel", "tech"], "invulnerable": true, "enclave": true,
			"researches": ["trait_dam_wardens"]},
	"bone_riders": {"hp": 3000, "size": 3, "armor": 0, "cost": {}, "build_ticks": 1, "sight": 6,
			"dropoff": ["food", "scrap", "fuel", "tech"], "invulnerable": true, "enclave": true,
			"researches": ["trait_bone_riders"], "trains": ["bone_rider"], "trains_require": "trait_bone_riders"},
	"foundry_children": {"hp": 3000, "size": 3, "armor": 0, "cost": {}, "build_ticks": 1, "sight": 6,
			"dropoff": ["food", "scrap", "fuel", "tech"], "invulnerable": true, "enclave": true,
			"researches": ["trait_foundry_children"], "trains": ["war_rig"], "trains_require": "trait_foundry_children"},
}
const UNIT_TAGS := {"scavenger": ["worker"], "militia": ["military", "infantry"], "crossbow": ["military", "ranged"],
		"warden": ["guard", "military", "infantry"], "sentinel": ["guard", "military", "ranged"],
		"bone_rider": ["military", "cavalry"], "war_rig": ["military", "siege"]}
const BUILDING_TAGS := {"wall": ["defense"], "watchtower": ["defense"], "rail_clan": ["enclave"],
		"signal_keepers": ["enclave"], "dam_wardens": ["enclave"], "bone_riders": ["enclave"],
		"foundry_children": ["enclave"]}
# effect: {"scope": "unit"|"building", "match": <type or tag>, "stat": <key>, "add": int (default 0), "pct": int (default 0)}
const RESEARCH := {
	"salvage_tools": {"name": "Salvage Tools", "cost": {"food": 100, "scrap": 50}, "ticks": 600, "requires": [],
			"effects": [{"scope": "unit", "match": "worker", "stat": "gather_ticks", "pct": -25}]},
	"pack_frames": {"name": "Pack Frames", "cost": {"food": 75, "scrap": 75}, "ticks": 500, "requires": [],
			"effects": [{"scope": "unit", "match": "worker", "stat": "carry", "add": 5}]},
	"irrigation_ditches": {"name": "Irrigation Ditches", "cost": {"scrap": 100, "fuel": 25}, "ticks": 600, "requires": [],
			"effects": [{"scope": "building", "match": "farm", "stat": "food", "add": 100}]},
	"honed_edges": {"name": "Honed Edges", "cost": {"scrap": 100, "fuel": 50}, "ticks": 700, "requires": [],
			"effects": [{"scope": "unit", "match": "infantry", "stat": "attack", "add": 1}]},
	"scrap_plating": {"name": "Scrap Plating", "cost": {"scrap": 150, "fuel": 50}, "ticks": 800, "requires": [],
			"effects": [{"scope": "unit", "match": "military", "stat": "armor", "add": 1}]},
	"heavy_plating": {"name": "Heavy Plating", "cost": {"scrap": 250, "fuel": 100, "tech": 25}, "ticks": 1000,
			"requires": ["scrap_plating"],
			"effects": [{"scope": "unit", "match": "military", "stat": "armor", "add": 1}]},
	"tension_strings": {"name": "Tension Strings", "cost": {"scrap": 100, "fuel": 75}, "ticks": 700, "requires": [],
			"effects": [{"scope": "unit", "match": "ranged", "stat": "range", "add": 1000},
						{"scope": "unit", "match": "ranged", "stat": "attack", "add": 1}]},
	"fortified_walls": {"name": "Fortified Walls", "cost": {"scrap": 150}, "ticks": 600, "requires": [],
			"effects": [{"scope": "building", "match": "defense", "stat": "armor", "add": 2}]},
	"signal_lenses": {"name": "Signal Lenses", "cost": {"scrap": 75, "fuel": 50}, "ticks": 500, "requires": [],
			"effects": [{"scope": "building", "match": "watchtower", "stat": "range", "add": 2000},
						{"scope": "building", "match": "watchtower", "stat": "sight", "add": 2}]},
	"trait_rail_clan": {"name": "Rail Link", "cost": {"scrap": 200, "fuel": 100, "tech": 50}, "ticks": 900, "requires": [],
			"trait": "rail_clan", "effects": []},
	"trait_signal_keepers": {"name": "Signal Network", "cost": {"scrap": 150, "tech": 50}, "ticks": 600, "requires": [],
			"trait": "signal_keepers", "effects": [{"scope": "building", "match": "enclave", "stat": "sight", "add": 10}]},
	"trait_dam_wardens": {"name": "Irrigation Works", "cost": {"scrap": 150, "fuel": 50, "tech": 50}, "ticks": 700,
			"requires": [], "trait": "dam_wardens",
			"effects": [{"scope": "unit", "match": "worker", "stat": "farm_harvest_pct", "add": -40}]},
	"trait_bone_riders": {"name": "Beast Taming", "cost": {"food": 150, "fuel": 100, "tech": 50}, "ticks": 800, "requires": [],
			"trait": "bone_riders", "effects": []},
	"trait_foundry_children": {"name": "War Foundry", "cost": {"scrap": 200, "fuel": 150, "tech": 75}, "ticks": 1000,
			"requires": [], "trait": "foundry_children", "effects": []},
}


static func unit_def(type: String) -> Dictionary:
	return UNITS.get(type, {})


static func building_def(type: String) -> Dictionary:
	return BUILDINGS.get(type, {})


## Missing keys: pop 0, dropoff [], trains [], attack 0 (callers pass the default).
static func stat(def: Dictionary, key: String, default: Variant) -> Variant:
	return def.get(key, default)
const CAPTURE_TICKS := 400  # 20 s of uncontested presence
const CAPTURE_RADIUS := 3  # Chebyshev tiles from the footprint
const GUARD_RESPAWN_TICKS := 1200  # one guard per 60 s while neutral and below GUARD_MAX
