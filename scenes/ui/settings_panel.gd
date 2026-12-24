class_name SettingsPanel
extends PanelContainer
## Settings overlay: volumes, interface scale, effects and language (GDD §14.3).
## Only forwards input to SettingsManager; holds no settings state itself.

signal closed

var _music: HSlider
var _sfx: HSlider
var _scale: HSlider
var _scale_value: Label
var _effects: CheckButton
var _language: OptionButton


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
	custom_minimum_size = Vector2(520, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	add_child(box)

	var title := Label.new()
	title.text = "settings.title"
	title.theme_type_variation = "SubtitleLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	_music = _slider_row(box, "settings.music_volume", 0.0, 1.0, 0.05, SettingsManager.music_volume)
	_music.value_changed.connect(SettingsManager.set_music_volume)
	_sfx = _slider_row(box, "settings.sfx_volume", 0.0, 1.0, 0.05, SettingsManager.sfx_volume)
	_sfx.value_changed.connect(SettingsManager.set_sfx_volume)
	_scale = _slider_row(box, "settings.ui_scale", SettingsManager.UI_SCALE_MIN, SettingsManager.UI_SCALE_MAX, 0.05, SettingsManager.ui_scale)
	_scale_value = Label.new()
	_scale_value.theme_type_variation = "DimLabel"
	_scale.get_parent().add_child(_scale_value)
	_update_scale_label(SettingsManager.ui_scale)
	_scale.value_changed.connect(_update_scale_label)
	# Applying scale on every step would move the slider under the cursor while
	# dragging, so the change is applied once input settles (mouse, touch or keys).
	var apply_timer := Timer.new()
	apply_timer.one_shot = true
	apply_timer.wait_time = 0.4
	apply_timer.timeout.connect(func() -> void: SettingsManager.set_ui_scale(_scale.value))
	add_child(apply_timer)
	_scale.value_changed.connect(func(_v: float) -> void: apply_timer.start())
	_scale.drag_ended.connect(func(_changed: bool) -> void:
		apply_timer.stop()
		SettingsManager.set_ui_scale(_scale.value))

	_effects = CheckButton.new()
	_effects.text = "settings.effects"
	_effects.button_pressed = SettingsManager.effects_enabled
	_effects.toggled.connect(SettingsManager.set_effects_enabled)
	box.add_child(_effects)

	var lang_row := HBoxContainer.new()
	var lang_label := Label.new()
	lang_label.text = "settings.language"
	lang_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_row.add_child(lang_label)
	_language = OptionButton.new()
	for code in SettingsManager.SUPPORTED_LOCALES:
		_language.add_item("lang." + code)
		_language.set_item_metadata(_language.item_count - 1, code)
		if code == SettingsManager.locale:
			_language.select(_language.item_count - 1)
	_language.item_selected.connect(func(index: int) -> void:
		SettingsManager.set_locale(str(_language.get_item_metadata(index))))
	lang_row.add_child(_language)
	box.add_child(lang_row)

	var close := Button.new()
	close.text = "settings.close"
	close.pressed.connect(func() -> void: closed.emit())
	box.add_child(close)
	close.grab_focus.call_deferred()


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
