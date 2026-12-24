class_name FloatingText
extends Label
## "+N" that pops, rises and fades where the player tapped. With reduced
## motion it only fades in place.


static func spawn(parent: Control, text_value: String, at: Vector2, color: Color) -> void:
	var l := FloatingText.new()
	l.text = text_value
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", UiTheme.font(24))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 6)
	parent.add_child(l)
	l.position = at - Vector2(20, 34)
	l.pivot_offset = Vector2(20, 16)
	var tween := l.create_tween().set_parallel()
	if SettingsManager.motion_enabled():
		l.scale = Vector2.ONE * 0.6
		tween.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(l, "position", l.position + Vector2(randf_range(-18.0, 18.0), -70.0), 0.85) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(0.3)
	tween.chain().tween_callback(l.queue_free)
