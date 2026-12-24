class_name Banner
extends VBoxContainer
## Large centred announcement for discoveries and new eras.

const HOLD_SEC: float = 2.6

## Emitted when the banner has faded out (not when its parent is freed).
signal finished


static func announce(parent: Control, kicker: String, title: String, effects: bool) -> Banner:
	var b := Banner.new()
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.alignment = BoxContainer.ALIGNMENT_CENTER
	var top := Label.new()
	top.text = kicker
	top.theme_type_variation = "SubtitleLabel"
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(top)
	var main := Label.new()
	main.text = title
	main.theme_type_variation = "TitleLabel"
	main.add_theme_font_size_override("font_size", UiTheme.font(44))
	main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_child(main)
	parent.add_child(b)
	b.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 150)
	b.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var tween := b.create_tween()
	if effects:
		b.modulate.a = 0.0
		tween.tween_property(b, "modulate:a", 1.0, 0.35)
	tween.tween_interval(HOLD_SEC)
	tween.tween_property(b, "modulate:a", 0.0, 0.6)
	tween.tween_callback(b.finished.emit)
	tween.tween_callback(b.queue_free)
	return b
