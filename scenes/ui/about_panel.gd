class_name AboutPanel
extends PanelContainer
## Version, credits and the licence texts that must accompany every build:
## Godot Engine (MIT) and the third-party components inside it.

signal closed

## Taps on the version that switch developer mode.
const DEV_TAPS: int = 7

var _taps: int = 0
var _made: Label


static func open_overlay(parent: Control) -> Control:
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.75)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := AboutPanel.new()
	panel.closed.connect(overlay.queue_free)
	center.add_child(panel)
	parent.add_child(overlay)
	return overlay


static func version_text() -> String:
	return "v%s" % ProjectSettings.get_setting("application/config/version")


func _ready() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	var title := Label.new()
	title.text = "BIOSPHERE %s" % version_text()
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	title.theme_type_variation = "SubtitleLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	title.gui_input.connect(_on_title_input)
	box.add_child(title)
	var made := Label.new()
	made.text = "about.made_with"
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_made = made
	box.add_child(made)
	var text := RichTextLabel.new()
	text.name = "Licences"
	text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	text.text = licence_text()
	text.focus_mode = Control.FOCUS_ALL
	var view := get_viewport_rect().size
	text.custom_minimum_size = Vector2(minf(820.0, view.x - 120.0), clampf(view.y - 330.0, 120.0, 420.0))
	box.add_child(text)
	var close := Button.new()
	close.name = "Close"
	close.text = "settings.close"
	close.custom_minimum_size = Vector2(0, 46)
	close.pressed.connect(_close)
	box.add_child(close)
	close.grab_focus.call_deferred()


## Engine licence, then every bundled component with its copyright holders,
## then the full text of each licence used.
static func licence_text() -> String:
	var parts := PackedStringArray(["Godot Engine\n\n" + Engine.get_license_text()])
	for component: Dictionary in Engine.get_copyright_info():
		var lines := PackedStringArray([str(component["name"])])
		for part: Dictionary in component["parts"]:
			for holder: String in part["copyright"]:
				lines.append("© " + holder)
			lines.append("License: " + str(part["license"]))
		parts.append("\n".join(lines))
	var licences := Engine.get_license_info()
	for id: String in licences:
		parts.append("%s\n\n%s" % [id, licences[id]])
	return "\n\n".join(parts)


func _on_title_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_taps += 1
		if _taps >= DEV_TAPS:
			_taps = 0
			SettingsManager.set_developer_mode(not SettingsManager.developer_mode)
			_made.text = "about.dev_on" if SettingsManager.developer_mode else "about.dev_off"


func _close() -> void:
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
