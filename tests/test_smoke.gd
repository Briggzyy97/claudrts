extends TestCase


func test_arithmetic_is_integer() -> void:
	assert_eq(7 / 2, 3)


func test_failure_is_reported_by_runner_selfcheck() -> void:
	var t := TestCase.new()
	t.assert_eq(1, 2, "expected")
	assert_eq(t.failures.size(), 1)


func test_assert_eq_compares_arrays_by_content() -> void:
	var typed: Array[Vector2i] = [Vector2i(1, 2), Vector2i(3, 4)]
	var untyped: Array = [Vector2i(1, 2), Vector2i(3, 4)]
	var t := TestCase.new()
	t.assert_eq(typed, untyped)
	t.assert_eq(untyped, typed)
	assert_eq(t.failures.size(), 0)
	t.assert_eq(typed, [Vector2i(1, 2)])
	assert_eq(t.failures.size(), 1)


func test_assert_eq_compares_dictionaries_by_content() -> void:
	var t := TestCase.new()
	t.assert_eq({"a": [1, 2], "b": 3}, {"b": 3, "a": [1, 2]})
	assert_eq(t.failures.size(), 0)
	t.assert_eq({"a": 1}, {"a": 2})
	assert_eq(t.failures.size(), 1)


func test_assert_helpers() -> void:
	var t := TestCase.new()
	t.assert_true(true)
	t.assert_false(false)
	t.assert_ne(1, 2)
	assert_eq(t.failures.size(), 0)
	t.assert_true(false)
	t.assert_false(true)
	t.assert_ne(1, 1)
	assert_eq(t.failures.size(), 3)
