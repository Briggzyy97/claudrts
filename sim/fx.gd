class_name Fx
## Fixed-point helpers. Positions are integer milli-tiles (SCALE per tile).

const SCALE := 1000


static func tile_center(t: Vector2i) -> Vector2i:
	return Vector2i(t.x * SCALE + SCALE / 2, t.y * SCALE + SCALE / 2)


static func to_tile(p: Vector2i) -> Vector2i:
	return Vector2i(p.x / SCALE, p.y / SCALE)


## Floor square root via integer Newton iteration.
static func isqrt(n: int) -> int:
	if n <= 0:
		return 0
	var x := n
	var y := (x + 1) / 2
	while y < x:
		x = y
		y = (x + n / x) / 2
	return x


static func dist(a: Vector2i, b: Vector2i) -> int:
	var dx := b.x - a.x
	var dy := b.y - a.y
	return isqrt(dx * dx + dy * dy)


static func step_toward(from: Vector2i, to: Vector2i, max_step: int) -> Vector2i:
	var d := dist(from, to)
	if d <= max_step:
		return to
	var dx := to.x - from.x
	var dy := to.y - from.y
	return Vector2i(from.x + max_step * dx / d, from.y + max_step * dy / d)
