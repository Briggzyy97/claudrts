class_name UnitAnimator
extends RefCounted
## Pure procedural unit animation: walk bob, attack lunge, gather swing.

const BOB_HEIGHT := 0.06
const MAX_LUNGE := 0.12
const MAX_RECOIL := 0.05  # ranged units kick back instead of lunging
const MAX_STEP_MILLI := 300


## state: moving, speed (tiles/s), attacking, attack_phase (0 = just fired .. 1 = ready),
## gathering, seed, ranged (optional). Returns {offset: Vector3, tilt: float (radians), lunge: float (metres)}.
static func pose(state: Dictionary, t: float) -> Dictionary:
	var offset := Vector3.ZERO
	var tilt := 0.0
	var lunge := 0.0
	var sd: int = state.get("seed", 0)
	var desync := float(sd % 97) * 0.6180339
	if state.get("moving", false):
		var period := 0.5 / maxf(state.get("speed", 0.0), 0.5)
		var ph := TAU * (t / period + desync)
		offset.y = BOB_HEIGHT * 0.5 * (1.0 - cos(ph))
		tilt = 0.05 * sin(ph)
	elif state.get("gathering", false):
		tilt = 0.18 * sin(t * 7.0 + desync * TAU)
	if state.get("attacking", false):
		var p: float = state.get("attack_phase", 1.0)
		if p < 0.5:
			var env := lerpf(0.0, 1.0, p / 0.1) if p < 0.1 else 1.0 - (p - 0.1) / 0.4
			lunge = (-MAX_RECOIL if state.get("ranged", false) else MAX_LUNGE) * env
	return {"offset": offset, "tilt": tilt, "lunge": lunge}


## True when a unit moved a walking-sized step in one sim tick (a larger jump is a teleport).
static func is_moving(prev: Vector2i, cur: Vector2i) -> bool:
	var d := Vector2(cur - prev).length()
	return d > 0.0 and d <= float(MAX_STEP_MILLI)


## Ranged units (attack range over 2 tiles) recoil instead of lunging.
static func is_ranged(type: String) -> bool:
	return Defs.unit_def(type).get("range", 0) > 2000
