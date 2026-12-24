class_name DialogPanel
extends Control
## Modal panel over a dimmed backdrop with a title, body lines and a close
## button. Frees itself when closed.

signal closed


static func open(parent: Control, title: String, lines: PackedStringArray, close_text: String) -> DialogPanel:
	var d := DialogPanel.new()
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.55)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	d.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.custom_minimum_size = Vector2(480, 0)
	panel.add_child(col)
	var t := Label.new()
	t.text = title
	t.theme_type_variation = "SubtitleLabel"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, mini(lines.size() + 1, 10) * 32)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	for line in lines:
		var l := Label.new()
		l.text = line
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(440, 0)
		body.add_child(l)
	var close := Button.new()
	close.text = close_text
	close.pressed.connect(d._close)
	col.add_child(close)
	parent.add_child(d)
	close.grab_focus.call_deferred()
	return d


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
	queue_free()
