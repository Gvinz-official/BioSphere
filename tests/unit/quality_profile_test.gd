extends TestCase
## Quality profiles (GDD §16.7) and release metadata.


func test_every_choice_is_complete() -> void:
	for level in QualityProfile.LEVELS:
		var p := QualityProfile.params(level)
		for key: String in ["render_scale", "msaa", "glow", "detail", "mobile_fps"]:
			check(p.has(key), "%s has %s" % [level, key])
	check_eq(QualityProfile.CHOICES.size(), QualityProfile.LEVELS.size() + 1)


func test_initial_level_follows_the_hardware() -> void:
	check_eq(QualityProfile.initial_level(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, false), "high")
	check_eq(QualityProfile.initial_level(RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, false), "medium")
	check_eq(QualityProfile.initial_level(RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, true), "medium")
	check_eq(QualityProfile.initial_level(RenderingDevice.DEVICE_TYPE_CPU, false), "low")


func test_lower_stops_at_low() -> void:
	check_eq(QualityProfile.lower("high"), "medium")
	check_eq(QualityProfile.lower("medium"), "low")
	check_eq(QualityProfile.lower("low"), "low")


## Seconds until the monitor asks for a lower profile, or -1 within a minute.
func _seconds_until_drop(m: QualityProfile.Monitor, fps: float) -> float:
	var t := 0.0
	while t < 60.0:
		t += 1.0 / fps
		if m.add_frame(1.0 / fps, 60.0):
			return t
	return -1.0


func test_monitor_drops_only_on_lasting_slowness() -> void:
	check_eq(_seconds_until_drop(QualityProfile.Monitor.new(), 60.0), -1.0, "smooth play keeps quality")
	check_eq(_seconds_until_drop(QualityProfile.Monitor.new(), 50.0), -1.0, "a slightly low rate keeps quality")
	var slow := _seconds_until_drop(QualityProfile.Monitor.new(), 30.0)
	check(slow > 10.0 and slow < 14.0, "slow play lowers quality after about 12 s, got %s" % slow)


func test_monitor_ignores_hitches_and_short_dips() -> void:
	var m := QualityProfile.Monitor.new()
	for i in 200:
		check(not m.add_frame(1.0, 60.0), "loading hitches are ignored")
	# One slow window between smooth ones is not enough.
	m = QualityProfile.Monitor.new()
	var dropped := false
	for round_index in 4:
		for i in 260:
			dropped = m.add_frame(1.0 / 60.0, 60.0) or dropped
		for i in 60:
			dropped = m.add_frame(1.0 / 30.0, 60.0) or dropped
	check(not dropped, "short dips keep quality")


func test_frame_caps() -> void:
	var manager: GDScript = load("res://autoload/quality_manager.gd")
	check_eq(manager.call("frame_cap", "high", false, true), 0, "desktop follows vsync")
	check_eq(manager.call("frame_cap", "high", false, false), 20, "a window in the background slows down")
	check_eq(manager.call("frame_cap", "low", true, true), 30, "low on phones saves battery")


func test_setting_applies_persists_and_resets_auto() -> void:
	var real_path := SettingsManager.settings_path
	var real_quality := SettingsManager.quality
	SettingsManager.settings_path = "user://quality_test_settings.cfg"
	SettingsManager.set_quality("low")
	var root := (Engine.get_main_loop() as SceneTree).root
	check_approx(root.scaling_3d_scale, 0.7, "low renders fewer pixels", 0.001)
	check_eq(root.msaa_3d, Viewport.MSAA_DISABLED)
	SettingsManager.set_quality("high")
	check_approx(root.scaling_3d_scale, 1.0, "high renders all pixels", 0.001)
	check_eq(root.msaa_3d, Viewport.MSAA_4X)
	SettingsManager.set_quality("nonsense")
	check_eq(SettingsManager.quality, "high", "unknown values are ignored")
	SettingsManager.remember_auto_quality("low", "Test GPU")
	SettingsManager.load_settings()
	check_eq(SettingsManager.quality, "high", "quality persists")
	check_eq(SettingsManager.auto_quality, "low")
	SettingsManager.set_quality("auto")
	check_eq(SettingsManager.auto_quality, "", "choosing auto measures again")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsManager.settings_path))
	SettingsManager.settings_path = real_path
	SettingsManager.load_settings()
	SettingsManager.quality = real_quality
	QualityManager.call("_resolve")


func test_version_is_the_same_everywhere() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version"))
	var presets := ConfigFile.new()
	check_eq(presets.load("res://export_presets.cfg"), OK)
	check_eq(presets.get_value("preset.1.options", "application/file_version"), version + ".0", "Windows file version")
	check_eq(presets.get_value("preset.1.options", "application/product_version"), version + ".0", "Windows product version")
	check_eq(presets.get_value("preset.2.options", "version/name"), version, "Android version")


func test_licence_text_is_included() -> void:
	var text := AboutPanel.licence_text()
	check(text.contains("Godot Engine contributors"), "engine licence is shown")
	check(text.contains("FreeType"), "bundled components are listed")
