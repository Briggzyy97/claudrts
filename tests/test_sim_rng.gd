extends TestCase


func test_same_seed_same_sequence() -> void:
	var a := SimRng.new(42)
	var b := SimRng.new(42)
	for i in 100:
		assert_eq(a.next_u32(), b.next_u32())


func test_different_seed_differs() -> void:
	assert_ne(SimRng.new(1).next_u32(), SimRng.new(2).next_u32())


func test_known_first_value() -> void:
	assert_eq(SimRng.new(1).next_u32(), 270369)


func test_range_inclusive_bounds() -> void:
	var r := SimRng.new(7)
	for i in 1000:
		var v := r.range_int(3, 5)
		assert_true(v >= 3 and v <= 5)
