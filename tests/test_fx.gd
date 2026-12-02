extends TestCase


func test_tile_center() -> void:
	assert_eq(Fx.tile_center(Vector2i(3, 4)), Vector2i(3500, 4500))


func test_to_tile() -> void:
	assert_eq(Fx.to_tile(Vector2i(3999, 4000)), Vector2i(3, 4))


func test_isqrt() -> void:
	assert_eq(Fx.isqrt(0), 0)
	assert_eq(Fx.isqrt(15), 3)
	assert_eq(Fx.isqrt(16), 4)
	assert_eq(Fx.isqrt(2_000_000_000_000), 1414213)


func test_dist() -> void:
	assert_eq(Fx.dist(Vector2i(0, 0), Vector2i(3000, 4000)), 5000)


func test_step_toward_partial() -> void:
	assert_eq(Fx.step_toward(Vector2i(0, 0), Vector2i(3000, 4000), 500), Vector2i(300, 400))


func test_step_toward_arrives() -> void:
	assert_eq(Fx.step_toward(Vector2i(0, 0), Vector2i(30, 40), 500), Vector2i(30, 40))
