extends Node
## Loads localization tables and drives Godot's TranslationServer (GDD §15).
##
## Tables are flat JSON objects (key -> text) in data/localization/<locale>.json.
## UI code uses stable keys only: set a key as a Control's text (auto-translated)
## or call tr(key). Adding a language means adding a table and listing the
## locale in SettingsManager.SUPPORTED_LOCALES; no game logic changes.

signal locale_changed(locale: String)

const LOCALIZATION_DIR: String = "res://data/localization"
const SUFFIX_COUNT: int = 11

var _tables: Dictionary = {}
var _styles: Dictionary = {}


func _ready() -> void:
	for code in SettingsManager.SUPPORTED_LOCALES:
		var table := load_table(code)
		_tables[code] = table
		var translation := Translation.new()
		translation.locale = code
		for key: String in table:
			translation.add_message(key, str(table[key]))
		TranslationServer.add_translation(translation)
		_styles[code] = _build_style(table)
	SettingsManager.setting_changed.connect(_on_setting_changed)
	_apply_locale(SettingsManager.locale)


static func load_table(code: String) -> Dictionary:
	var path := LOCALIZATION_DIR.path_join(code + ".json")
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Localization: %s is missing or not a JSON object" % path)
		return {}
	return parsed


func get_table(code: String) -> Dictionary:
	return _tables.get(code, {})


func current_locale() -> String:
	return TranslationServer.get_locale().substr(0, 2)


func number_style() -> NumberFormatter.Style:
	var style: Variant = _styles.get(current_locale())
	return style if style is NumberFormatter.Style else NumberFormatter.Style.new()


func format_number(value: BigNumber) -> String:
	return NumberFormatter.format(value, number_style())


func format_duration(seconds: int) -> String:
	return NumberFormatter.format_duration(seconds, {
		"d": tr(&"time.d"), "h": tr(&"time.h"), "m": tr(&"time.m"), "s": tr(&"time.s"),
	})


func _build_style(table: Dictionary) -> NumberFormatter.Style:
	var style := NumberFormatter.Style.new()
	style.decimal_separator = str(table.get("num.decimal_separator", "."))
	style.suffix_separator = str(table.get("num.suffix_separator", ""))
	var suffixes := PackedStringArray()
	for i in range(1, SUFFIX_COUNT + 1):
		var key := "num.suffix.%d" % i
		if not table.has(key):
			break
		suffixes.append(str(table[key]))
	style.suffixes = suffixes
	return style


func _apply_locale(code: String) -> void:
	TranslationServer.set_locale(code)
	locale_changed.emit(code)


func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == &"locale":
		_apply_locale(str(value))
