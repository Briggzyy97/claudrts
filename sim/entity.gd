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
var max_hp: int = 0

# building state
var complete: bool = true
var progress: int = 0
var queue: Array[String] = []
var train_timer: int = 0
var held_timer: int = 0  # train_timer of a pop-blocked unit parked while a research jumped ahead
var rally: Vector2i = Vector2i(-1, -1)
var cooldown: int = 0
var last_attacker: int = -1  # id of whoever last damaged this entity

# unit state
var order: String = "idle"  # "idle" | "move" | "gather" | "build" | "attack"
var path: Array[Vector2i] = []
var path_pending: bool = false  # queued in World.path_queue, not yet computed
var path_goal: Vector2i = Vector2i(-1, -1)
var target_id: int = -1
var gather_res: String = ""
var gather_state: String = ""  # "to_resource" | "harvesting" | "to_dropoff"
var carry_res: String = ""
var carry: int = 0
var timer: int = 0
var repath_at: int = 0  # earliest tick for the next chase re-plan
var chase_tile: Vector2i = Vector2i(-1, -1)  # tile of the unit when it last planned a chase
var ignore_id: int = -1  # target auto-acquire skips (found unreachable)
var ignore_until: int = 0
var amove_goal: Vector2i = Vector2i(-1, -1)  # attack-move destination (-1 = none)
var auto_target: bool = false  # current attack target was auto-acquired (leash applies)
var home_id: int = -1  # guards: id of the enclave they defend (-1 = not a guard)
var home_tile: Vector2i = Vector2i(-1, -1)  # guards: tile they return to
var capture_player: int = -1  # enclaves: player currently capturing (-1 = none)
var capture_progress: int = 0  # enclaves: 0..CAPTURE_TICKS
var guard_timer: int = 0  # enclaves: ticks toward the next guard respawn
var guard_spawns: int = 0  # enclaves: guards respawned so far (alternates warden/sentinel)
