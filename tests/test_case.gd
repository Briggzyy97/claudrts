class_name TestCase
extends RefCounted
## Base class for tests. Failures are recorded in `failures`.

var failures: Array[String] = []


func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	if not _equal(actual, expected):
		_fail("expected %s, got %s" % [var_to_str(expected), var_to_str(actual)], msg)


func assert_ne(a: Variant, b: Variant, msg: String = "") -> void:
	if _equal(a, b):
		_fail("expected values to differ, both %s" % var_to_str(a), msg)


func assert_true(cond: bool, msg: String = "") -> void:
	if not cond:
		_fail("expected true", msg)


func assert_false(cond: bool, msg: String = "") -> void:
	if cond:
		_fail("expected false", msg)


func _fail(detail: String, msg: String) -> void:
	failures.append(detail if msg == "" else "%s (%s)" % [msg, detail])


## Content comparison: arrays element-wise (typed and untyped compare equal),
## dictionaries key/value, everything else with ==.
func _equal(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		var aa: Array = a
		var ba: Array = b
		if aa.size() != ba.size():
			return false
		for i in aa.size():
			if not _equal(aa[i], ba[i]):
				return false
		return true
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			return false
		for k in da:
			if not db.has(k) or not _equal(da[k], db[k]):
				return false
		return true
	if typeof(a) != typeof(b):
		var both_num: bool = (typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT) \
			and (typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT)
		if not both_num:
			return false
	return a == b
