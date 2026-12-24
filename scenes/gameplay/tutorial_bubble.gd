class_name TutorialBubble
extends PanelContainer
## Shows the active tutorial step with a dismiss button (GDD §4.2).

signal dismissed(step_id: String)

var _label: Label
var _step_id: String = ""


func _ready() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(460, 0)
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_label)
	var ok := Button.new()
	ok.text = "game.dismiss"
	ok.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ok.focus_mode = Control.FOCUS_NONE
	ok.pressed.connect(func() -> void:
		if not _step_id.is_empty():
			dismissed.emit(_step_id))
	row.add_child(ok)
	visible = false


func show_step(step: Dictionary) -> void:
	var id := str(step.get("id", ""))
	if id.is_empty():
		_step_id = ""
		visible = false
		return
	_label.text = tr(StringName(str(step.get("text_key", ""))))
	if id == _step_id and visible:
		return
	_step_id = id
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.3)


func current_step() -> String:
	return _step_id if visible else ""
