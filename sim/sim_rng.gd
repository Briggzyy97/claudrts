class_name SimRng
extends RefCounted
## Deterministic xorshift32 RNG.

var _state: int


func _init(seed: int) -> void:
	_state = seed & 0xFFFFFFFF
	if _state == 0:
		_state = 0x9E3779B9


func next_u32() -> int:
	var x := _state
	x = (x ^ (x << 13)) & 0xFFFFFFFF
	x = (x ^ (x >> 17)) & 0xFFFFFFFF
	x = (x ^ (x << 5)) & 0xFFFFFFFF
	_state = x
	return x


func range_int(lo: int, hi: int) -> int:
	return lo + next_u32() % (hi - lo + 1)
