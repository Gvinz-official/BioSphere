class_name ColoniesView
extends Control
## Colonies screen (GDD §7.5): colonies grow by themselves; the player only
## picks each colony's specialization, which can be changed at any time for
## free. Presentation only: growth and output rules live in GameModel/Modifiers.

signal closed

const REFRESH_SEC: float = 0.25
const TWO_COLUMNS_WIDTH: float = 960.0

var model: GameModel
var palette: Dictionary = {}

var _list: GridContainer
var _empty: Label
var _cards: Array[Dictionary] = [] ## per colony: {level, bar, next, yield, buttons: {spec -> Button}}
var _built_key: String = ""
var _timer: float = 0.0


func _init(p_model: GameModel, p_palette: Dictionary) -> void:
	model = p_model
	palette = p_palette


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color(palette["bg"], 0.92)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 16
	root.offset_top = 16
	root.offset_right = -16
	root.offset_bottom = -16
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	root.add_child(top)
	var title := Label.new()
	title.text = "colonies.title"
	title.theme_type_variation = "SubtitleLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var close := Button.new()
	close.name = "CloseButton"
	close.text = "research.close"
	close.pressed.connect(_on_close_pressed)
	top.add_child(close)

	var hint := Label.new()
	hint.text = "colonies.hint"
	hint.theme_type_variation = "DimLabel"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)

	_empty = Label.new()
	_empty.text = "colonies.none"
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_empty)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list = GridContainer.new()
	_list.columns = 2
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("h_separation", 12)
	_list.add_theme_constant_override("v_separation", 12)
	scroll.add_child(_list)

	resized.connect(_fit_columns)
	_fit_columns()
	model.colonies_changed.connect(_on_colonies_changed)
	model.colony_founded.connect(_on_colony_founded)
	LocalizationManager.locale_changed.connect(_on_locale_changed)
	_refresh()


func _fit_columns() -> void:
	_list.columns = 2 if size.x >= TWO_COLUMNS_WIDTH * SettingsManager.text_scale else 1


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH_SEC
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _on_close_pressed() -> void:
	closed.emit()


func _on_colonies_changed() -> void:
	_refresh()


func _on_colony_founded(_index: int) -> void:
	_refresh()


func _on_locale_changed(_code: String) -> void:
	_built_key = ""
	_refresh()


func select_specialization(index: int, spec_id: String) -> void:
	model.set_colony_specialization(index, spec_id)
	_refresh()


func _refresh() -> void:
	var key := "%d|%s" % [model.colony_count(), TranslationServer.get_locale()]
	if key != _built_key:
		_built_key = key
		_build_cards()
	_empty.visible = model.colony_count() == 0
	for i in _cards.size():
		_update_card(i)


func _build_cards() -> void:
	# Detach before freeing so rebuilt controls keep their names (tests look them up).
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_cards.clear()
	for i in model.colony_count():
		var panel := PanelContainer.new()
		panel.name = "Colony_%d" % i
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list.add_child(panel)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		panel.add_child(box)
		var header := HBoxContainer.new()
		box.add_child(header)
		var name_label := Label.new()
		name_label.text = tr(&"colonies.name").format({"n": i + 1})
		name_label.theme_type_variation = "SubtitleLabel"
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(name_label)
		var level := Label.new()
		level.theme_type_variation = "ValueLabel"
		header.add_child(level)
		var bar := ProgressBar.new()
		bar.max_value = 1.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 10)
		box.add_child(bar)
		var next := Label.new()
		next.theme_type_variation = "DimLabel"
		box.add_child(next)
		# Wraps to a second line when the names are long or the text is large.
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 6)
		row.add_theme_constant_override("v_separation", 6)
		box.add_child(row)
		var group := ButtonGroup.new()
		var buttons := {}
		for spec_id in model.content.specialization_ids():
			var b := Button.new()
			b.name = "Spec_%d_%s" % [i, spec_id]
			b.toggle_mode = true
			b.button_group = group
			b.text = tr(StringName(model.content.name_key("specialization", spec_id)))
			b.tooltip_text = tr(StringName(str(model.content.specialization(spec_id).get("desc_key", ""))))
			var color: Array = model.content.specialization(spec_id).get("color", [1, 1, 1])
			b.add_theme_color_override("font_pressed_color", Color(float(color[0]), float(color[1]), float(color[2])))
			b.pressed.connect(select_specialization.bind(i, spec_id))
			row.add_child(b)
			buttons[spec_id] = b
		var yield_label := Label.new()
		yield_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(yield_label)
		_cards.append({"level": level, "bar": bar, "next": next, "yield": yield_label, "buttons": buttons})


func _update_card(i: int) -> void:
	var card := _cards[i]
	var level := model.colony_level(i)
	(card["level"] as Label).text = tr(&"colonies.level").format({"level": level, "max": model.modifiers.colony_max_level})
	var bar := card["bar"] as ProgressBar
	var next := card["next"] as Label
	if model.colony_at_max(i):
		bar.value = 1.0
		next.text = tr(&"colonies.max")
	else:
		bar.value = model.colony_progress(i)
		var left := (1.0 - model.colony_progress(i)) * model.modifiers.colony_level_seconds(level)
		next.text = tr(&"colonies.next").format({"time": LocalizationManager.format_duration(ceili(left))})
	var spec_id := model.colony_spec(i)
	for id: String in card["buttons"]:
		(card["buttons"][id] as Button).set_pressed_no_signal(id == spec_id)
	(card["yield"] as Label).text = tr(&"colonies.yield").format({"text": _yield_text(spec_id, level)})


func _yield_text(spec_id: String, level: int) -> String:
	var spec := model.content.specialization(spec_id)
	var levels := float(level) * model.modifiers.colony_output_factor(spec_id)
	var parts := PackedStringArray()
	for p_v: Variant in spec.get("produces", []):
		var p: Dictionary = p_v
		var res := str(p.get("resource", ""))
		var amount := BigNumber.from_variant(p.get("amount", 0)).mul_float(levels * model.modifiers.multiplier(res))
		parts.append(tr(&"colonies.yield_production").format({
			"amount": LocalizationManager.format_number(amount),
			"resource": tr(StringName(model.content.name_key("resource", res)))}))
	for x_v: Variant in spec.get("multiplies", []):
		var x: Dictionary = x_v
		var res := str(x.get("resource", ""))
		parts.append(tr(&"colonies.yield_multiplier").format({
			"factor": LocalizationManager.format_number(BigNumber.from_float(1.0 + float(x.get("per_level", 0.0)) * levels)),
			"resource": tr(StringName(model.content.name_key("resource", res)))}))
	var growth := float(spec.get("growth_per_level", 0.0)) * levels
	if growth > 0.0:
		parts.append(tr(&"colonies.yield_growth").format({
			"percent": LocalizationManager.format_number(BigNumber.from_float(roundf(growth * 100.0)))}))
	return ", ".join(parts)
