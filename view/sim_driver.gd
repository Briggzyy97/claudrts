class_name SimDriver
extends RefCounted
## Fixed-step driver: converts frame time into whole sim ticks.
## View code (floats allowed); the World itself stays integer/deterministic.

const MAX_TICKS_PER_FRAME := 5
const EPSILON := 1e-6

var world: World
var pending: Array = []
var accumulator: float = 0.0
## Optional, called after every World.step (view effects diff once per tick).
var on_tick: Callable = Callable()


func _init(p_world: World) -> void:
	world = p_world


func queue(cmd: Dictionary) -> void:
	pending.append(cmd)


func tick_length() -> float:
	return 1.0 / World.TICK_RATE


## Adds `delta` seconds and runs up to MAX_TICKS_PER_FRAME ticks. Pending
## commands go into the first tick run. Returns the number of ticks run.
func advance(delta: float) -> int:
	var dt := tick_length()
	accumulator += maxf(delta, 0.0)
	var ran := 0
	while ran < MAX_TICKS_PER_FRAME and accumulator + EPSILON >= dt:
		var cmds := pending
		pending = []
		world.step(cmds)
		if on_tick.is_valid():
			on_tick.call()
		accumulator -= dt
		ran += 1
	if accumulator + EPSILON >= dt:
		# Fell too far behind: drop the excess instead of spiralling.
		accumulator = 0.0
	accumulator = maxf(accumulator, 0.0)
	return ran


## Interpolation factor between prev_pos and pos, 0..1.
func alpha() -> float:
	return clampf(accumulator / tick_length(), 0.0, 1.0)
