class_name NumberFormatter
extends RefCounted
## Converts [BigNumber] values to display strings (GDD §16.5).
##
## Pure presentation: never used for economy math. Locale-specific pieces
## (decimal separator, magnitude suffixes) come from a [NumberFormatter.Style]
## built by LocalizationManager from the localization tables.


class Style:
	var decimal_separator: String = "."
	## Suffix for 10^3, 10^6, 10^9, ... Beyond the list scientific notation is used.
	var suffixes: PackedStringArray = PackedStringArray(["K", "M", "B", "T"])
	## Separator between the number and its suffix ("1.50K" vs "1,50 тыс.").
	var suffix_separator: String = ""
	## Maximum fractional digits for values below 1000 (trailing zeros trimmed).
	var small_decimals: int = 2


static func format(value: BigNumber, style: Style = null) -> String:
	if style == null:
		style = Style.new()
	if value.is_zero():
		return "0"
	if value.is_negative():
		return "-" + format(value.abs_value(), style)

	var e := value.exponent
	if e < -style.small_decimals:
		return _scientific(value, style)
	if e < 3:
		return _small(value.to_float(), style)

	var group := e / 3
	var within := e - group * 3
	var decimals := 2 - within
	var scaled := snappedf(value.mantissa * pow(10.0, within), pow(10.0, -decimals))
	if scaled >= 1000.0:
		group += 1
		scaled /= 1000.0
		decimals = 2
	if group > style.suffixes.size():
		return _scientific(value, style)
	return _fixed(scaled, decimals, style) + style.suffix_separator + style.suffixes[group - 1]


## Formats a duration in seconds as "1h 05m" style using provided unit labels.
## [param units] maps "d", "h", "m", "s" to localized labels.
static func format_duration(total_seconds: int, units: Dictionary) -> String:
	var secs := maxi(total_seconds, 0)
	var days := secs / 86400
	var hours := (secs % 86400) / 3600
	var minutes := (secs % 3600) / 60
	var seconds := secs % 60
	var parts := PackedStringArray()
	if days > 0:
		parts.append("%d%s" % [days, units.get("d", "d")])
	if hours > 0 or days > 0:
		parts.append("%d%s" % [hours, units.get("h", "h")])
	if days == 0:
		parts.append("%d%s" % [minutes, units.get("m", "m")])
	if days == 0 and hours == 0:
		parts.append("%d%s" % [seconds, units.get("s", "s")])
	return " ".join(parts)


static func _small(v: float, style: Style) -> String:
	var text := _fixed(snappedf(v, pow(10.0, -style.small_decimals)), style.small_decimals, style)
	if text.contains(style.decimal_separator):
		text = text.rstrip("0").trim_suffix(style.decimal_separator)
	return text


static func _scientific(value: BigNumber, style: Style) -> String:
	var m := snappedf(value.mantissa, 0.01)
	var e := value.exponent
	if absf(m) >= 10.0:
		m /= 10.0
		e += 1
	return _fixed(m, 2, style) + "e" + str(e)


static func _fixed(v: float, decimals: int, style: Style) -> String:
	var text: String = ("%." + str(decimals) + "f") % v
	return text.replace(".", style.decimal_separator) if style.decimal_separator != "." else text
