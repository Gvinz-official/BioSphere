extends TestCase


func _ru() -> NumberFormatter.Style:
	var s := NumberFormatter.Style.new()
	s.decimal_separator = ","
	s.suffix_separator = " "
	s.suffixes = PackedStringArray(["тыс.", "млн"])
	return s


func test_small_values() -> void:
	check_eq(NumberFormatter.format(BigNumber.zero()), "0")
	check_eq(NumberFormatter.format(BigNumber.from_float(7.0)), "7")
	check_eq(NumberFormatter.format(BigNumber.from_float(12.5)), "12.5")
	check_eq(NumberFormatter.format(BigNumber.from_float(0.05)), "0.05")
	check_eq(NumberFormatter.format(BigNumber.from_float(999.0)), "999")
	check_eq(NumberFormatter.format(BigNumber.from_float(-42.0)), "-42")


func test_suffixes_with_three_significant_digits() -> void:
	check_eq(NumberFormatter.format(BigNumber.from_float(1000.0)), "1.00K")
	check_eq(NumberFormatter.format(BigNumber.from_float(12345.0)), "12.3K")
	check_eq(NumberFormatter.format(BigNumber.from_float(123456.0)), "123K")
	check_eq(NumberFormatter.format(BigNumber.from_float(2500000.0)), "2.50M")


func test_rounding_carries_into_next_suffix() -> void:
	check_eq(NumberFormatter.format(BigNumber.from_float(999999.0)), "1.00M")


func test_scientific_beyond_suffixes_and_tiny_values() -> void:
	check_eq(NumberFormatter.format(BigNumber.new(1.234, 45)), "1.23e45")
	check_eq(NumberFormatter.format(BigNumber.new(9.999, 45)), "1.00e46")
	check_eq(NumberFormatter.format(BigNumber.from_float(0.00042)), "4.20e-4")


func test_locale_style() -> void:
	var ru := _ru()
	check_eq(NumberFormatter.format(BigNumber.from_float(1500.0), ru), "1,50 тыс.")
	check_eq(NumberFormatter.format(BigNumber.from_float(12.5), ru), "12,5")
	check_eq(NumberFormatter.format(BigNumber.new(1.0, 9), ru), "1,00e9", "past the suffix list")


func test_duration() -> void:
	var units := {"d": "d", "h": "h", "m": "m", "s": "s"}
	check_eq(NumberFormatter.format_duration(45, units), "0m 45s")
	check_eq(NumberFormatter.format_duration(3725, units), "1h 2m")
	check_eq(NumberFormatter.format_duration(90061, units), "1d 1h")
	check_eq(NumberFormatter.format_duration(-5, units), "0m 0s")
