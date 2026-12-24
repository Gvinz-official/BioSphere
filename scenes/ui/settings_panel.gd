class_name SettingsPanel
extends PanelContainer
## Settings overlay (GDD §14.3): volumes and language; interface scale, text
## size, effects, reduced motion and high contrast.
## Only forwards input to SettingsManager; holds no settings state itself.

signal closed

var _music: HSlider
var _sfx: HSlider
var _scale: HSlider
var _scale_value: Label
var _effects: CheckButton
var _motion: CheckButton
var _contrast: CheckButton
var _text_size: OptionButton
var _language: OptionButton
var _quality: OptionButton
var _apply_timer: Timer


## Shows the panel centred over a dimmed backdrop; the overlay frees itself
## when the panel closes. Returns the overlay so callers can avoid duplicates.
static func open_overlay(parent: Control) -> Control:
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.6)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := SettingsPanel.new()
	panel.closed.connect(overlay.queue_free)
	center.add_child(panel)
	parent.add_child(overlay)
	return overlay


func _ready() -> void:
	custom_minimum_size = Vector2(820, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	add_child(box)

	var title := Label.new()
	title.text = "settings.title"
	title.theme_type_variation = "SubtitleLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	# Two columns: sound and language | screen and accessibility.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 32)
	box.add_child(columns)
	var left := _column(columns, "settings.section_sound")
	var right := _column(columns, "settings.section_display")

	_music = _slider_row(left, "settings.music_volume", 0.0, 1.0, 0.05, SettingsManager.music_volume)
	_music.name = "MusicSlider"
	_music.value_changed.connect(SettingsManager.set_music_volume)
	_sfx = _slider_row(left, "settings.sfx_volume", 0.0, 1.0, 0.05, SettingsManager.sfx_volume)
	_sfx.name = "SfxSlider"
	_sfx.value_changed.connect(SettingsManager.set_sfx_volume)

	_quality = _option_row(left, "settings.quality", "Quality")
	for choice in QualityProfile.CHOICES:
		_quality.add_item("settings.quality_" + choice)
		_quality.set_item_metadata(_quality.item_count - 1, choice)
		if choice == SettingsManager.quality:
			_quality.select(_quality.item_count - 1)
	_quality.item_selected.connect(_on_quality_selected)

	var lang_row := HBoxContainer.new()
	var lang_label := Label.new()
	lang_label.text = "settings.language"
	lang_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_row.add_child(lang_label)
	_language = OptionButton.new()
	_language.name = "Language"
	for code in SettingsManager.SUPPORTED_LOCALES:
		_language.add_item("lang." + code)
		_language.set_item_metadata(_language.item_count - 1, code)
		if code == SettingsManager.locale:
			_language.select(_language.item_count - 1)
	_language.item_selected.connect(_on_language_selected)
	lang_row.add_child(_language)
	left.add_child(lang_row)

	_scale = _slider_row(right, "settings.ui_scale", SettingsManager.UI_SCALE_MIN, SettingsManager.UI_SCALE_MAX, 0.05, SettingsManager.ui_scale)
	_scale_value = Label.new()
	_scale_value.theme_type_variation = "DimLabel"
	_scale.get_parent().add_child(_scale_value)
	_update_scale_label(SettingsManager.ui_scale)
	_scale.value_changed.connect(_update_scale_label)
	# Applying scale on every step would move the slider under the cursor while
	# dragging, so the change is applied once input settles (mouse, touch or keys).
	_apply_timer = Timer.new()
	_apply_timer.one_shot = true
	_apply_timer.wait_time = 0.4
	_apply_timer.timeout.connect(_apply_scale)
	add_child(_apply_timer)
	_scale.value_changed.connect(_on_scale_moved)
	_scale.drag_ended.connect(_on_scale_drag_ended)

	var text_row := HBoxContainer.new()
	var text_label := Label.new()
	text_label.text = "settings.text_size"
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_row.add_child(text_label)
	_text_size = OptionButton.new()
	_text_size.name = "TextSize"
	for i in SettingsManager.TEXT_SCALES.size():
		_text_size.add_item("settings.text_size_%d" % i)
		if is_equal_approx(SettingsManager.TEXT_SCALES[i], SettingsManager.text_scale):
			_text_size.select(i)
	_text_size.item_selected.connect(_on_text_size_selected)
	text_row.add_child(_text_size)
	right.add_child(text_row)

	_effects = _check(right, "settings.effects", SettingsManager.effects_enabled, "Effects")
	_effects.toggled.connect(SettingsManager.set_effects_enabled)
	_motion = _check(right, "settings.reduce_motion", SettingsManager.reduce_motion, "ReduceMotion")
	_motion.toggled.connect(SettingsManager.set_reduce_motion)
	_contrast = _check(right, "settings.high_contrast", SettingsManager.high_contrast, "HighContrast")
	_contrast.toggled.connect(SettingsManager.set_high_contrast)

	var about := Button.new()
	about.name = "About"
	about.text = "settings.about"
	about.pressed.connect(_open_about)
	left.add_child(about)

	var close := Button.new()
	close.name = "Close"
	close.text = "settings.close"
	close.custom_minimum_size = Vector2(0, 46)
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus.call_deferred()


func _column(parent: Container, title_key: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 12)
	var heading := Label.new()
	heading.text = title_key
	heading.theme_type_variation = "DimLabel"
	col.add_child(heading)
	parent.add_child(col)
	return col


func _check(parent: Container, key: String, value: bool, node_name: String) -> CheckButton:
	var c := CheckButton.new()
	c.name = node_name
	c.text = key
	c.button_pressed = value
	c.custom_minimum_size = Vector2(0, 40)
	parent.add_child(c)
	return c


func _option_row(parent: Container, key: String, node_name: String) -> OptionButton:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = key
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var option := OptionButton.new()
	option.name = node_name
	row.add_child(option)
	parent.add_child(row)
	return option


func _on_quality_selected(index: int) -> void:
	SettingsManager.set_quality(str(_quality.get_item_metadata(index)))


## The overlay covers the whole settings overlay this panel sits in.
func _open_about() -> void:
	AboutPanel.open_overlay(get_parent().get_parent() as Control)


func _on_language_selected(index: int) -> void:
	SettingsManager.set_locale(str(_language.get_item_metadata(index)))


func _on_text_size_selected(index: int) -> void:
	SettingsManager.set_text_scale(SettingsManager.TEXT_SCALES[index])


func _on_scale_moved(_value: float) -> void:
	_apply_timer.start()


func _on_scale_drag_ended(_changed: bool) -> void:
	_apply_timer.stop()
	_apply_scale()


func _apply_scale() -> void:
	SettingsManager.set_ui_scale(_scale.value)


func _close() -> void:
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _slider_row(parent: Container, label_key: String, min_v: float, max_v: float, step: float, value: float) -> HSlider:
	var col := VBoxContainer.new()
	var label := Label.new()
	label.text = label_key
	col.add_child(label)
	var row := HBoxContainer.new()
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(0, 32)
	row.add_child(slider)
	col.add_child(row)
	parent.add_child(col)
	return slider


func _update_scale_label(value: float) -> void:
	_scale_value.text = "%d%%" % roundi(value * 100.0)
