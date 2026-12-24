extends Node
## Applies the chosen quality profile (GDD §16.7) to the main viewport and
## lowers the automatic one when the device cannot keep up. Worlds listen to
## [signal profile_changed] for their own details.
##
## The game is often left running, so the frame rate also drops while its
## window is not focused.

signal profile_changed(level: String)

const TARGET_FPS: float = 60.0
const UNFOCUSED_FPS: int = 20

var level: String = QualityProfile.MEDIUM

var _monitor: QualityProfile.Monitor = QualityProfile.Monitor.new()
var _focused: bool = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SettingsManager.setting_changed.connect(_on_setting_changed)
	_resolve()


func _process(delta: float) -> void:
	if not _focused or SettingsManager.quality != QualityProfile.AUTO or level == QualityProfile.LOW \
			or DisplayServer.get_name() == "headless":
		return
	if _monitor.add_frame(delta, target_fps()):
		level = QualityProfile.lower(level)
		SettingsManager.remember_auto_quality(level, adapter_id())
		_apply()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_set_focused(false)
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_set_focused(true)


func params() -> Dictionary:
	return QualityProfile.params(level)


## The frame rate this screen can show at the current profile.
func target_fps() -> float:
	var refresh := DisplayServer.screen_get_refresh_rate()
	var target := minf(TARGET_FPS, refresh) if refresh > 0.0 else TARGET_FPS
	var cap := frame_cap(level, OS.has_feature("mobile"), true)
	return minf(target, cap) if cap > 0 else target


## Frame rate limit; 0 leaves it to vsync.
static func frame_cap(for_level: String, mobile: bool, focused: bool) -> int:
	if mobile:
		return int(QualityProfile.params(for_level)["mobile_fps"])
	return 0 if focused else UNFOCUSED_FPS


static func adapter_id() -> String:
	return RenderingServer.get_video_adapter_name()


func _resolve() -> void:
	var choice := SettingsManager.quality
	if choice == QualityProfile.AUTO:
		# What was measured earlier holds only for the same graphics card.
		if QualityProfile.is_level(SettingsManager.auto_quality) and SettingsManager.auto_quality_adapter == adapter_id():
			choice = SettingsManager.auto_quality
		else:
			choice = QualityProfile.initial_level(RenderingServer.get_video_adapter_type(), OS.has_feature("mobile"))
	level = choice
	_apply()


func _apply() -> void:
	_monitor.restart()
	var p := params()
	var root := get_tree().root
	root.scaling_3d_scale = float(p["render_scale"])
	root.msaa_3d = int(p["msaa"]) as Viewport.MSAA
	_apply_frame_cap()
	profile_changed.emit(level)


func _apply_frame_cap() -> void:
	Engine.max_fps = frame_cap(level, OS.has_feature("mobile"), _focused)


func _set_focused(value: bool) -> void:
	_focused = value
	_monitor.restart()
	_apply_frame_cap()


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	if key == &"quality":
		_resolve()
