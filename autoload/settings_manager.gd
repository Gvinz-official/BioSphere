extends Node
## Player settings persisted between launches (GDD §13.3, §14.3).
##
## Settings live in their own file, separate from save slots, so they survive
## slot deletion and Prestige.

signal setting_changed(key: StringName, value: Variant)

const SETTINGS_PATH: String = "user://settings.cfg"
const SUPPORTED_LOCALES: PackedStringArray = ["en", "ru"]
const UI_SCALE_MIN: float = 0.75
const UI_SCALE_MAX: float = 2.0
const AUTOSAVE_MIN_SEC: int = 15

var music_volume: float = 0.8
var sfx_volume: float = 0.8
var ui_scale: float = 1.0
var effects_enabled: bool = true
var locale: String = ""
var autosave_interval_sec: int = 60

## Overridable in tests to avoid touching the real settings file.
var settings_path: String = SETTINGS_PATH


func _ready() -> void:
	load_settings()
	_apply_ui_scale()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(settings_path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		push_warning("Settings: could not read %s (%s); using defaults" % [settings_path, error_string(err)])
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
	ui_scale = clampf(float(cfg.get_value("ui", "scale", ui_scale)), UI_SCALE_MIN, UI_SCALE_MAX)
	effects_enabled = bool(cfg.get_value("ui", "effects_enabled", effects_enabled))
	autosave_interval_sec = maxi(int(cfg.get_value("game", "autosave_interval_sec", autosave_interval_sec)), AUTOSAVE_MIN_SEC)
	var saved_locale := str(cfg.get_value("ui", "locale", ""))
	locale = saved_locale if SUPPORTED_LOCALES.has(saved_locale) else detect_os_locale()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("ui", "scale", ui_scale)
	cfg.set_value("ui", "effects_enabled", effects_enabled)
	cfg.set_value("ui", "locale", locale)
	cfg.set_value("game", "autosave_interval_sec", autosave_interval_sec)
	var err := cfg.save(settings_path)
	if err != OK:
		push_error("Settings: could not write %s (%s)" % [settings_path, error_string(err)])


func set_music_volume(value: float) -> void:
	_update(&"music_volume", clampf(value, 0.0, 1.0))


func set_sfx_volume(value: float) -> void:
	_update(&"sfx_volume", clampf(value, 0.0, 1.0))


func set_ui_scale(value: float) -> void:
	_update(&"ui_scale", clampf(value, UI_SCALE_MIN, UI_SCALE_MAX))
	_apply_ui_scale()


func set_effects_enabled(value: bool) -> void:
	_update(&"effects_enabled", value)


func set_locale(value: String) -> void:
	if not SUPPORTED_LOCALES.has(value):
		push_warning("Settings: unsupported locale '%s'" % value)
		return
	_update(&"locale", value)


static func detect_os_locale() -> String:
	var lang := OS.get_locale_language()
	return lang if SUPPORTED_LOCALES.has(lang) else "en"


func _update(key: StringName, value: Variant) -> void:
	if get(key) == value:
		return
	set(key, value)
	save_settings()
	setting_changed.emit(key, value)


func _apply_ui_scale() -> void:
	if is_inside_tree():
		get_tree().root.content_scale_factor = ui_scale
