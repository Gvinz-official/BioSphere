extends Node
## Player settings persisted between launches (GDD §13.3, §14.3).
##
## Settings live in their own file, separate from save slots, so they survive
## slot deletion and Prestige.

signal setting_changed(key: StringName, value: Variant)

const SETTINGS_PATH: String = "user://settings.cfg"
const SUPPORTED_LOCALES: PackedStringArray = ["en", "ru"]
const UI_SCALE_MIN: float = 0.75
## Above this the base 1280×720 layout no longer fits the screen.
const UI_SCALE_MAX: float = 1.25
const AUTOSAVE_MIN_SEC: int = 15
## Text size steps offered in the settings (accessibility).
const TEXT_SCALES: Array[float] = [1.0, 1.15, 1.3]
## Phones and tablets start with a larger interface for touch (GDD §14.2).
const MOBILE_UI_SCALE: float = 1.15

var music_volume: float = 0.8
var sfx_volume: float = 0.8
var ui_scale: float = 1.0
var effects_enabled: bool = true
var locale: String = ""
var autosave_interval_sec: int = 60
## Accessibility (GDD §14.3): text size, a high-contrast theme, and less
## motion (no camera spin, bounces, slides or screen transitions).
var text_scale: float = 1.0
var high_contrast: bool = false
var reduce_motion: bool = false
## Shows the developer panel. On in debug builds; in a release build it is
## turned on by tapping the version in "About" several times.
var developer_mode: bool = OS.is_debug_build()
## Rendering quality (GDD §16.7): a [QualityProfile] choice. The automatic
## result is remembered per graphics card so quality does not drop anew at
## every launch.
var quality: String = QualityProfile.AUTO
var auto_quality: String = ""
var auto_quality_adapter: String = ""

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
	ui_scale = clampf(float(cfg.get_value("ui", "scale", default_ui_scale())), UI_SCALE_MIN, UI_SCALE_MAX)
	effects_enabled = bool(cfg.get_value("ui", "effects_enabled", effects_enabled))
	text_scale = nearest_text_scale(float(cfg.get_value("accessibility", "text_scale", text_scale)))
	high_contrast = bool(cfg.get_value("accessibility", "high_contrast", high_contrast))
	reduce_motion = bool(cfg.get_value("accessibility", "reduce_motion", reduce_motion))
	developer_mode = bool(cfg.get_value("game", "developer_mode", developer_mode))
	var saved_quality := str(cfg.get_value("video", "quality", quality))
	quality = saved_quality if QualityProfile.CHOICES.has(saved_quality) else QualityProfile.AUTO
	auto_quality = str(cfg.get_value("video", "auto_quality", ""))
	auto_quality_adapter = str(cfg.get_value("video", "auto_quality_adapter", ""))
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
	cfg.set_value("accessibility", "text_scale", text_scale)
	cfg.set_value("accessibility", "high_contrast", high_contrast)
	cfg.set_value("accessibility", "reduce_motion", reduce_motion)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "auto_quality", auto_quality)
	cfg.set_value("video", "auto_quality_adapter", auto_quality_adapter)
	cfg.set_value("game", "autosave_interval_sec", autosave_interval_sec)
	cfg.set_value("game", "developer_mode", developer_mode)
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


func set_text_scale(value: float) -> void:
	_update(&"text_scale", nearest_text_scale(value))


func set_high_contrast(value: bool) -> void:
	_update(&"high_contrast", value)


func set_reduce_motion(value: bool) -> void:
	_update(&"reduce_motion", value)


func set_developer_mode(value: bool) -> void:
	_update(&"developer_mode", value)


## Choosing automatic quality again starts the measurement over.
func set_quality(value: String) -> void:
	if not QualityProfile.CHOICES.has(value):
		push_warning("Settings: unknown quality '%s'" % value)
		return
	if value == QualityProfile.AUTO and quality != value:
		auto_quality = ""
		auto_quality_adapter = ""
	_update(&"quality", value)


func remember_auto_quality(level: String, adapter: String) -> void:
	auto_quality = level
	auto_quality_adapter = adapter
	save_settings()


## True when animations that move things (bounces, slides, spins, screen
## transitions) should play.
func motion_enabled() -> bool:
	return effects_enabled and not reduce_motion


static func default_ui_scale() -> float:
	return MOBILE_UI_SCALE if OS.has_feature("mobile") else 1.0


static func nearest_text_scale(value: float) -> float:
	var best := TEXT_SCALES[0]
	for s in TEXT_SCALES:
		if absf(s - value) < absf(best - value):
			best = s
	return best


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
