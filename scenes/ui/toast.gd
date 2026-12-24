class_name Toast
extends PanelContainer
## Short self-dismissing notice at the bottom of the screen.

const VISIBLE_SEC: float = 3.0


static func show_message(parent: Node, text: String) -> void:
	var toast := Toast.new()
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(320, 0)
	toast.add_child(label)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(toast)
	toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 40)
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var tween := toast.create_tween()
	toast.modulate.a = 0.0
	tween.tween_property(toast, "modulate:a", 1.0, 0.2)
	tween.tween_interval(VISIBLE_SEC)
	tween.tween_property(toast, "modulate:a", 0.0, 0.4)
	tween.tween_callback(toast.queue_free)
