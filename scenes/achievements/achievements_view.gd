class_name AchievementsView
extends Control
## Achievements screen (GDD §11.2): ordinary, hidden and multi-tier
## achievements with progress toward the next tier. Hidden ones show no
## details until earned. Presentation only: rules live in Achievements/GameModel.

signal closed

const REFRESH_SEC: float = 0.5

var model: GameModel
var palette: Dictionary = {}

var _list: GridContainer
var _progress: Label
var _key: String = ""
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
	title.text = "achievements.title"
	title.theme_type_variation = "SubtitleLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_progress = Label.new()
	_progress.theme_type_variation = "ValueLabel"
	top.add_child(_progress)
	var close := Button.new()
	close.name = "CloseButton"
	close.text = "research.close"
	close.pressed.connect(_on_close_pressed)
	top.add_child(close)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	_list = GridContainer.new()
	_list.columns = 2
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("h_separation", 8)
	_list.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_list)

	model.achievement_unlocked.connect(_on_achievement_unlocked)
	LocalizationManager.locale_changed.connect(_on_locale_changed)
	_refresh()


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


func _on_achievement_unlocked(_id: String, _tier: int) -> void:
	_refresh()


func _on_locale_changed(_code: String) -> void:
	_key = ""
	_refresh()


func _refresh() -> void:
	var earned := 0
	var total := 0
	var parts := PackedStringArray([TranslationServer.get_locale()])
	for id in model.content.achievement_ids():
		var tiers := Achievements.thresholds(model.content.achievement(id)).size()
		total += tiers
		earned += model.achievement_tier(id)
		parts.append("%s:%d:%d" % [id, model.achievement_tier(id), int(model.achievement_progress(id))])
	_progress.text = tr(&"achievements.progress").format({"earned": earned, "total": total})
	var key := "|".join(parts)
	if key == _key:
		return
	_key = key
	_build()


func _build() -> void:
	# Detach before freeing so rebuilt rows keep their names (tests look them up).
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for id in model.content.achievement_ids():
		_list.add_child(_row(id))


func _row(id: String) -> Control:
	var def := model.content.achievement(id)
	var tiers := Achievements.thresholds(def)
	var tier := model.achievement_tier(id)
	var hidden := bool(def.get("hidden", false)) and tier == 0
	var panel := PanelContainer.new()
	panel.name = "Achievement_" + id
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(420, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var name_label := Label.new()
	name_label.text = tr(&"achievements.hidden") if hidden else tr(StringName(str(def.get("name_key", ""))))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_color_override("font_color", palette["text"] if tier > 0 else palette["text_dim"])
	header.add_child(name_label)
	var status := Label.new()
	status.add_theme_color_override("font_color", palette["accent_alt"] if tier >= tiers.size() else palette["text_dim"])
	if tiers.size() > 1:
		status.text = tr(&"achievements.tier").format({"tier": tier, "max": tiers.size()})
	elif tier > 0:
		status.text = tr(&"achievements.done")
	header.add_child(status)
	var desc := Label.new()
	desc.theme_type_variation = "DimLabel"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var target := tiers[mini(tier, tiers.size() - 1)]
	desc.text = tr(&"achievements.hidden_desc") if hidden else tr(StringName(str(def.get("desc_key", "")))).format({
		"target": LocalizationManager.format_number(BigNumber.from_float(target))})
	box.add_child(desc)
	if not hidden and tiers.size() > 1 and tier < tiers.size():
		var bar := ProgressBar.new()
		bar.max_value = target
		bar.value = minf(model.achievement_progress(id), target)
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		box.add_child(bar)
		var next := Label.new()
		next.theme_type_variation = "DimLabel"
		next.text = tr(&"achievements.next").format({
			"value": LocalizationManager.format_number(BigNumber.from_float(model.achievement_progress(id))),
			"target": LocalizationManager.format_number(BigNumber.from_float(target))})
		box.add_child(next)
	return panel
