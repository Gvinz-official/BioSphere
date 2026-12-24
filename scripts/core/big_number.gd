class_name BigNumber
extends RefCounted
## Immutable arbitrary-magnitude number for the economy (GDD §16.5).
##
## Value = mantissa × 10^exponent, where 1 <= |mantissa| < 10, or mantissa == 0.
## Every operation returns a new instance; never mutate [member mantissa] or
## [member exponent] directly. Formatting lives in [NumberFormatter], not here.

## When exponents differ by more than this, the smaller operand cannot change
## a double-precision mantissa, so addition simply returns the larger one.
const PRECISION_GAP: int = 17
const _LN10: float = 2.302585092994046

var mantissa: float = 0.0
var exponent: int = 0


func _init(p_mantissa: float = 0.0, p_exponent: int = 0) -> void:
	mantissa = p_mantissa
	exponent = p_exponent
	_normalize()


# --- Construction -----------------------------------------------------------

static func zero() -> BigNumber:
	return BigNumber.new(0.0, 0)


static func one() -> BigNumber:
	return BigNumber.new(1.0, 0)


static func from_float(value: float) -> BigNumber:
	return BigNumber.new(value, 0)


## Accepts a number, a numeric string ("1.5e400", "250"), a [BigNumber],
## or the serialized form produced by [method to_serialized].
## Anything unparseable becomes zero (anomaly protection, GDD §9.2).
static func from_variant(value: Variant) -> BigNumber:
	match typeof(value):
		TYPE_INT, TYPE_FLOAT:
			return BigNumber.from_float(float(value))
		TYPE_STRING, TYPE_STRING_NAME:
			return BigNumber.parse(str(value))
		TYPE_ARRAY:
			var arr: Array = value
			if arr.size() == 2 and _is_number(arr[0]) and _is_number(arr[1]):
				return BigNumber.new(float(arr[0]), int(arr[1]))
		TYPE_OBJECT:
			if value is BigNumber:
				return value
	return BigNumber.zero()


## Parses "123", "-4.5", "1.5e400" or "2E-3". Invalid input yields zero.
static func parse(text: String) -> BigNumber:
	var s := text.strip_edges().to_lower()
	if s.is_empty():
		return BigNumber.zero()
	var e_pos := s.find("e")
	if e_pos == -1:
		return BigNumber.from_float(s.to_float()) if s.is_valid_float() else BigNumber.zero()
	var m_text := s.substr(0, e_pos)
	var e_text := s.substr(e_pos + 1)
	if not m_text.is_valid_float() or not e_text.is_valid_int():
		return BigNumber.zero()
	return BigNumber.new(m_text.to_float(), e_text.to_int())


# --- Arithmetic -------------------------------------------------------------

func add(other: BigNumber) -> BigNumber:
	if other.is_zero():
		return self
	if is_zero():
		return other
	var diff := exponent - other.exponent
	if diff > PRECISION_GAP:
		return self
	if diff < -PRECISION_GAP:
		return other
	if diff >= 0:
		return BigNumber.new(mantissa + other.mantissa * pow(10.0, -diff), exponent)
	return BigNumber.new(other.mantissa + mantissa * pow(10.0, diff), other.exponent)


func sub(other: BigNumber) -> BigNumber:
	return add(other.negated())


func mul(other: BigNumber) -> BigNumber:
	if is_zero() or other.is_zero():
		return BigNumber.zero()
	return BigNumber.new(mantissa * other.mantissa, exponent + other.exponent)


## Division by zero is reported and yields zero instead of infinity.
func div(other: BigNumber) -> BigNumber:
	if other.is_zero():
		push_error("BigNumber: division by zero")
		return BigNumber.zero()
	if is_zero():
		return BigNumber.zero()
	return BigNumber.new(mantissa / other.mantissa, exponent - other.exponent)


func mul_float(factor: float) -> BigNumber:
	return mul(BigNumber.from_float(factor))


func div_float(divisor: float) -> BigNumber:
	return div(BigNumber.from_float(divisor))


## Raises a non-negative number to a real power. Negative bases yield zero
## (the economy never needs them) and report an error.
func pow_float(power: float) -> BigNumber:
	if is_zero():
		return BigNumber.one() if power == 0.0 else BigNumber.zero()
	if mantissa < 0.0:
		push_error("BigNumber: pow_float of a negative number is not supported")
		return BigNumber.zero()
	var result_log := log10() * power
	var e := floori(result_log)
	return BigNumber.new(pow(10.0, result_log - e), e)


func negated() -> BigNumber:
	return BigNumber.new(-mantissa, exponent)


func abs_value() -> BigNumber:
	return BigNumber.new(absf(mantissa), exponent)


## Clamps negatives to zero; used wherever a quantity cannot go below zero.
func max_zero() -> BigNumber:
	return BigNumber.zero() if mantissa < 0.0 else self


# --- Comparison -------------------------------------------------------------

## Returns -1, 0 or 1. Mantissas within floating-point tolerance compare equal.
func compare(other: BigNumber) -> int:
	var s1 := _sign()
	var s2 := other._sign()
	if s1 != s2:
		return 1 if s1 > s2 else -1
	if s1 == 0:
		return 0
	if exponent != other.exponent:
		var by_exp := 1 if exponent > other.exponent else -1
		return by_exp * s1
	if is_equal_approx(mantissa, other.mantissa):
		return 0
	return 1 if mantissa > other.mantissa else -1


func gt(other: BigNumber) -> bool:
	return compare(other) > 0


func gte(other: BigNumber) -> bool:
	return compare(other) >= 0


func lt(other: BigNumber) -> bool:
	return compare(other) < 0


func lte(other: BigNumber) -> bool:
	return compare(other) <= 0


func eq(other: BigNumber) -> bool:
	return compare(other) == 0


func is_zero() -> bool:
	return mantissa == 0.0


func is_negative() -> bool:
	return mantissa < 0.0


static func max_of(a: BigNumber, b: BigNumber) -> BigNumber:
	return a if a.gte(b) else b


static func min_of(a: BigNumber, b: BigNumber) -> BigNumber:
	return a if a.lte(b) else b


# --- Conversion -------------------------------------------------------------

## Base-10 logarithm of the absolute value; -INF for zero.
func log10() -> float:
	if is_zero():
		return -INF
	return log(absf(mantissa)) / _LN10 + exponent


## Lossy conversion; returns ±INF beyond the double range.
func to_float() -> float:
	if is_zero():
		return 0.0
	if exponent > 308:
		return INF if mantissa > 0.0 else -INF
	if exponent < -307:
		return 0.0
	return mantissa * pow(10.0, exponent)


## JSON-safe form: [mantissa, exponent]. Serialize with full float precision.
func to_serialized() -> Array:
	return [mantissa, exponent]


func _to_string() -> String:
	return "%se%d" % [str(mantissa), exponent]


# --- Internals --------------------------------------------------------------

func _sign() -> int:
	if mantissa > 0.0:
		return 1
	if mantissa < 0.0:
		return -1
	return 0


func _normalize() -> void:
	if is_nan(mantissa) or is_inf(mantissa):
		push_error("BigNumber: non-finite mantissa sanitized to zero")
		mantissa = 0.0
	if mantissa == 0.0:
		exponent = 0
		return
	var shift := floori(log(absf(mantissa)) / _LN10)
	if shift != 0:
		# Two steps keep pow() finite for subnormal inputs (shift near -324).
		var half := shift / 2
		mantissa /= pow(10.0, half)
		mantissa /= pow(10.0, shift - half)
		exponent += shift
	# Correct off-by-one results of the floating-point logarithm.
	if absf(mantissa) >= 10.0:
		mantissa /= 10.0
		exponent += 1
	elif absf(mantissa) < 1.0:
		mantissa *= 10.0
		exponent -= 1


static func _is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT
