class_name Entity
extends RefCounted

var id: int = 0
var owner: int = -1  # -1 = neutral
var kind: String = ""  # "unit" | "building" | "resource"
var type: String = ""
var pos: Vector2i = Vector2i.ZERO  # milli-tiles; buildings: centre of footprint
var prev_pos: Vector2i = Vector2i.ZERO
var hp: int = 0
var tile: Vector2i = Vector2i.ZERO  # resource tile / building top-left
var footprint: int = 1
var amount: int = 0

# unit state
var order: String = "idle"  # "idle" | "move" | "gather"
var path: Array[Vector2i] = []
var path_pending: bool = false  # queued in World.path_queue, not yet computed
var path_goal: Vector2i = Vector2i(-1, -1)
var target_id: int = -1
var gather_res: String = ""
var gather_state: String = ""  # "to_resource" | "harvesting" | "to_dropoff"
var carry_res: String = ""
var carry: int = 0
var timer: int = 0
