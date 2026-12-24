extends Control
## Main menu: save slots, settings, quit.

var _slot_list: VBoxContainer
var _overlay: Control


func _ready() -> void:
	theme = UiTheme.build()
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	col.custom_minimum_size = Vector2(720, 0)
	center.add_child(col)

	var title := Label.new()
	title.text = "app.title"
	title.theme_type_variation = "TitleLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "app.subtitle"
	subtitle.theme_type_variation = "SubtitleLabel"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(subtitle)

	col.add_child(_spacer(12))
	_slot_list = VBoxContainer.new()
	_slot_list.add_theme_constant_override("separation", 10)
	col.add_child(_slot_list)
	col.add_child(_spacer(12))

	var settings := Button.new()
	settings.text = "menu.settings"
	settings.pressed.connect(_open_settings)
	col.add_child(settings)

	if not OS.has_feature("mobile"):
		var quit := Button.new()
		quit.text = "menu.quit"
		quit.pressed.connect(func() -> void: get_tree().quit())
		col.add_child(quit)

	LocalizationManager.locale_changed.connect(_on_locale_changed)
	_refresh_slots()


func _on_locale_changed(_code: String) -> void:
	_refresh_slots()


func _refresh_slots() -> void:
	for child in _slot_list.get_children():
		child.queue_free()
	for info in SaveManager.list_slots():
		_slot_list.add_child(_build_slot_row(info))
	var first := _slot_list.get_child(0) if _slot_list.get_child_count() > 0 else null
	if first:
		var btn: Button = first.find_child("Primary", true, false)
		if btn:
			btn.grab_focus.call_deferred()


func _build_slot_row(info: SaveManager.SlotInfo) -> Control:
	var panel := PanelContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_col)
	var name_label := Label.new()
	name_label.text = tr(&"menu.slot_title").format({"n": info.slot + 1})
	text_col.add_child(name_label)
	var detail := Label.new()
	detail.theme_type_variation = "DimLabel"
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_col.add_child(detail)

	match info.status:
		SaveStorage.LoadStatus.OK, SaveStorage.LoadStatus.RESTORED_FROM_BACKUP:
			var era := ContentDB.content.era(info.era_id)
			detail.text = tr(&"menu.slot_info").format({
				"era": tr(str(era.get("name_key", info.era_id))),
				"time": LocalizationManager.format_duration(info.play_time_sec),
			})
			row.add_child(_button("menu.continue", _continue.bind(info.slot), "Primary"))
			row.add_child(_button("menu.new_game", _confirm.bind("menu.confirm_overwrite", _new_game.bind(info.slot))))
			row.add_child(_button("menu.delete", _confirm.bind("menu.confirm_delete", _delete.bind(info.slot))))
		SaveStorage.LoadStatus.NOT_FOUND:
			detail.text = tr(&"menu.slot_empty")
			row.add_child(_button("menu.new_game", _new_game.bind(info.slot), "Primary"))
		SaveStorage.LoadStatus.UNSUPPORTED_VERSION:
			# Never offer to overwrite: the save may still open in a newer build.
			detail.text = tr(&"menu.slot_unsupported")
		_:
			detail.text = tr(&"menu.slot_corrupted")
			row.add_child(_button("menu.new_game", _confirm.bind("menu.confirm_overwrite", _new_game.bind(info.slot)), "Primary"))
			row.add_child(_button("menu.delete", _confirm.bind("menu.confirm_delete", _delete.bind(info.slot))))
	return panel


func _button(key: String, action: Callable, node_name: String = "") -> Button:
	var b := Button.new()
	b.text = key
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not node_name.is_empty():
		b.name = node_name
	b.pressed.connect(action)
	return b


func _continue(slot: int) -> void:
	var result := SaveManager.load_slot(slot)
	if result.is_success():
		SceneRouter.goto_gameplay(get_tree())
	else:
		_refresh_slots()


func _new_game(slot: int) -> void:
	if SaveManager.start_new_game(slot) == OK:
		SceneRouter.goto_gameplay(get_tree())


func _delete(slot: int) -> void:
	SaveManager.delete_slot(slot)
	_refresh_slots()


func _confirm(message_key: String, action: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = message_key
	dialog.ok_button_text = "menu.confirm"
	dialog.cancel_button_text = "menu.cancel"
	dialog.confirmed.connect(action)
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()


func _open_settings() -> void:
	if not is_instance_valid(_overlay):
		_overlay = SettingsPanel.open_overlay(self)


static func _spacer(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	return c
