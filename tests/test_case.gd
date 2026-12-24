class_name TestCase
extends RefCounted
## Minimal base class for headless tests. Methods named test_* are run by
## tests/test_runner.gd; each assertion failure is recorded, not thrown.

var failures: PackedStringArray = PackedStringArray()


func before_each() -> void:
	pass


func after_each() -> void:
	pass


func check(condition: bool, message: String = "expected true") -> void:
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%sexpected <%s> but got <%s>" % [_prefix(message), str(expected), str(actual)])


func check_approx(actual: float, expected: float, message: String = "", tolerance: float = 1e-9) -> void:
	var scale := maxf(1.0, absf(expected))
	if absf(actual - expected) > tolerance * scale:
		failures.append("%sexpected ≈%s but got %s" % [_prefix(message), str(expected), str(actual)])


func check_big(actual: BigNumber, expected: BigNumber, message: String = "") -> void:
	if not actual.eq(expected):
		failures.append("%sexpected %s but got %s" % [_prefix(message), str(expected), str(actual)])


static func _prefix(message: String) -> String:
	return "" if message.is_empty() else message + ": "
