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
# speed in milli-tiles/tick (60 = 1.2 tiles/s); gather 1 unit per 40 ticks = 0.5/s
const UNITS := {"scavenger": {"hp": 25, "speed": 60, "carry": 10, "gather_ticks": 40}}
const BUILDINGS := {"hub": {"hp": 2000, "size": 3, "dropoff": true}}
