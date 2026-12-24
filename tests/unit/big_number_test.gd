extends TestCase


func test_normalizes_mantissa_and_exponent() -> void:
	var n := BigNumber.from_float(12345.0)
	check_approx(n.mantissa, 1.2345)
	check_eq(n.exponent, 4)
	var exact := BigNumber.from_float(1000.0)
	check_approx(exact.mantissa, 1.0, "power of ten")
	check_eq(exact.exponent, 3, "power of ten exponent")
	var small := BigNumber.from_float(0.00042)
	check_approx(small.mantissa, 4.2)
	check_eq(small.exponent, -4)


func test_zero_and_non_finite_inputs() -> void:
	check(BigNumber.zero().is_zero())
	check(BigNumber.new(0.0, 99).is_zero(), "zero mantissa ignores exponent")
	check_eq(BigNumber.new(0.0, 99).exponent, 0)
	check(BigNumber.from_float(NAN).is_zero(), "NaN sanitized")
	check(BigNumber.from_float(INF).is_zero(), "INF sanitized")


func test_add_and_sub() -> void:
	check_big(BigNumber.from_float(150.0).add(BigNumber.from_float(850.0)), BigNumber.from_float(1000.0))
	check_big(BigNumber.from_float(5.0).sub(BigNumber.from_float(5.0)), BigNumber.zero(), "cancel to zero")
	check_big(BigNumber.from_float(3.0).sub(BigNumber.from_float(5.0)), BigNumber.from_float(-2.0))
	var huge := BigNumber.new(1.0, 100)
	check(huge.add(BigNumber.one()) == huge, "negligible addend returns the larger operand")
	check_big(BigNumber.one().add(huge), huge)


func test_add_beyond_float_range() -> void:
	var a := BigNumber.new(5.0, 400)
	var b := BigNumber.new(5.0, 400)
	var sum := a.add(b)
	check_approx(sum.mantissa, 1.0)
	check_eq(sum.exponent, 401)


func test_mul_div() -> void:
	var a := BigNumber.new(2.0, 200)
	var b := BigNumber.new(5.0, 250)
	var p := a.mul(b)
	check_approx(p.mantissa, 1.0)
	check_eq(p.exponent, 451)
	check_big(p.div(b), a, "division inverts multiplication")
	check_big(BigNumber.from_float(10.0).mul_float(0.5), BigNumber.from_float(5.0))
	check_big(BigNumber.zero().mul(a), BigNumber.zero())


func test_division_by_zero_yields_zero() -> void:
	check(BigNumber.from_float(5.0).div(BigNumber.zero()).is_zero())


func test_pow_float() -> void:
	check_big(BigNumber.from_float(2.0).pow_float(10.0), BigNumber.from_float(1024.0))
	var big := BigNumber.new(1.0, 100).pow_float(5.0)
	check_eq(big.exponent, 500)
	check_approx(big.mantissa, 1.0, "", 1e-6)
	check_big(BigNumber.from_float(1.15).pow_float(0.0), BigNumber.one())
	check(BigNumber.zero().pow_float(2.0).is_zero())


func test_compare() -> void:
	var small := BigNumber.from_float(999.0)
	var big := BigNumber.from_float(1000.0)
	check(big.gt(small))
	check(small.lt(big))
	check(big.gte(BigNumber.from_float(1000.0)))
	check(BigNumber.from_float(-5.0).lt(BigNumber.from_float(-4.0)), "negatives")
	check(BigNumber.from_float(-1.0).lt(BigNumber.zero()))
	check(BigNumber.new(-1.0, 10).lt(BigNumber.new(-1.0, 5)), "larger negative magnitude is smaller")
	check(BigNumber.from_float(0.1).add(BigNumber.from_float(0.2)).eq(BigNumber.from_float(0.3)), "tolerant equality")
	check_eq(BigNumber.zero().compare(BigNumber.zero()), 0)


func test_parse_and_from_variant() -> void:
	check_big(BigNumber.parse("1.5e400"), BigNumber.new(1.5, 400))
	check_big(BigNumber.parse(" 250 "), BigNumber.from_float(250.0))
	check_big(BigNumber.parse("2E-3"), BigNumber.from_float(0.002))
	check(BigNumber.parse("abc").is_zero(), "garbage is zero")
	check(BigNumber.parse("1e").is_zero(), "incomplete exponent is zero")
	check_big(BigNumber.from_variant(42), BigNumber.from_float(42.0))
	check_big(BigNumber.from_variant([3.0, 1000]), BigNumber.new(3.0, 1000))
	check(BigNumber.from_variant({"x": 1}).is_zero(), "unsupported type is zero")


func test_serialization_roundtrip_through_json() -> void:
	var original := BigNumber.new(1.2345678901234567, 12345)
	var text := JSON.stringify({"v": original.to_serialized()}, "", true, true)
	var parsed: Dictionary = JSON.parse_string(text)
	var restored := BigNumber.from_variant(parsed["v"])
	check_eq(restored.exponent, original.exponent)
	check_eq(restored.mantissa, original.mantissa, "mantissa keeps full precision")


func test_log10_and_to_float() -> void:
	check_approx(BigNumber.from_float(1000.0).log10(), 3.0)
	check(is_inf(BigNumber.new(2.0, 500).to_float()), "beyond double range is INF")
	check_approx(BigNumber.from_float(123.5).to_float(), 123.5)


func test_max_zero_and_min_max() -> void:
	check(BigNumber.from_float(-3.0).max_zero().is_zero())
	check_big(BigNumber.max_of(BigNumber.one(), BigNumber.from_float(2.0)), BigNumber.from_float(2.0))
	check_big(BigNumber.min_of(BigNumber.one(), BigNumber.from_float(2.0)), BigNumber.one())
