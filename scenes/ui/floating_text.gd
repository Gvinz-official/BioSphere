class_name FloatingText
extends Label
## "+N" that rises and fades where the player tapped.


static func spawn(parent: Control, text_value: String, at: Vector2, color: Color) -> void:
	var l := FloatingText.new()
	l.text = text_value
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	l.position = at - Vector2(20, 30)
	var tween := l.create_tween().set_parallel()
	tween.tween_property(l, "position:y", l.position.y - 60.0, 0.8)
	tween.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.2)
	tween.chain().tween_callback(l.queue_free)
