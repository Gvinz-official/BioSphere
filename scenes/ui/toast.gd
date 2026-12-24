class_name Toast
extends PanelContainer
## Short self-dismissing notices, stacked in the bottom-left corner above the
## HUD's bottom row, so that several events at once stay readable and clear of
## the tutorial hint, the research button and the details panels on the right.

const VISIBLE_SEC: float = 3.0
const MAX_VISIBLE: int = 4
const STACK_NAME: String = "ToastStack"
const BOTTOM_CLEARANCE: float = 140.0


static func show_message(parent: Node, text: String) -> void:
	var stack := _stack(parent)
	# Drop the oldest notices when many arrive at once.
	while stack.get_child_count() >= MAX_VISIBLE:
		var oldest := stack.get_child(0)
		stack.remove_child(oldest)
		oldest.queue_free()
	var toast := Toast.new()
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(260, 0)
	label.add_theme_font_size_override("font_size", UiTheme.font(16))
	toast.add_child(label)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(toast)
	var tween := toast.create_tween()
	toast.modulate.a = 0.0
	tween.tween_property(toast, "modulate:a", 1.0, 0.2)
	tween.tween_interval(VISIBLE_SEC)
	tween.tween_property(toast, "modulate:a", 0.0, 0.4)
	tween.tween_callback(toast.queue_free)


static func _stack(parent: Node) -> VBoxContainer:
	var existing := parent.get_node_or_null(STACK_NAME)
	if existing is VBoxContainer:
		parent.move_child(existing, -1)
		return existing
	var stack := VBoxContainer.new()
	stack.name = STACK_NAME
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.add_theme_constant_override("separation", 6)
	parent.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	stack.offset_top -= BOTTOM_CLEARANCE
	stack.offset_bottom -= BOTTOM_CLEARANCE
	stack.grow_horizontal = Control.GROW_DIRECTION_END
	stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return stack
