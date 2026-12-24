extends Control
## Stage 0 gameplay shell: the starting atom, the first resource, save and
## navigation. The 3D planet and research tree replace the placeholder later.

const CLICK_RESOURCE: String = "interaction_energy"

var _amount_label: Label
var _resource_name: Label
var _per_click: Label
var _hint: Label
var _overlay: Control
var _tapped_once: bool = false


func _ready() -> void:
	theme = UiTheme.build(_era_palette())
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
	add_child(root)

	# Top bar: resource readout and actions.
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	root.add_child(bar)
	var res_panel := PanelContainer.new()
	var res_col := VBoxContainer.new()
	res_panel.add_child(res_col)
	_resource_name = Label.new()
	_resource_name.theme_type_variation = "DimLabel"
	res_col.add_child(_resource_name)
	_amount_label = Label.new()
	_amount_label.theme_type_variation = "ValueLabel"
	res_col.add_child(_amount_label)
	bar.add_child(res_panel)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(_button("game.save", _save))
	bar.add_child(_button("game.settings", _open_settings))
	bar.add_child(_button("game.menu", _back_to_menu))

	# Centre: the atom.
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(center)
	var atom_col := VBoxContainer.new()
	atom_col.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(atom_col)
	var atom := AtomView.new()
	atom.custom_minimum_size = Vector2(320, 320)
	atom.tapped.connect(_on_atom_tapped)
	atom_col.add_child(atom)
	_per_click = Label.new()
	_per_click.theme_type_variation = "DimLabel"
	_per_click.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	atom_col.add_child(_per_click)
	_hint = Label.new()
	_hint.text = "game.hint_first"
	_hint.theme_type_variation = "SubtitleLabel"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	atom_col.add_child(_hint)

	GameState.resource_changed.connect(_on_resource_changed)
	LocalizationManager.locale_changed.connect(func(_code: String) -> void: _refresh())
	SaveManager.save_failed.connect(func(_slot: int, _err: Error) -> void:
		Toast.show_message(self, tr(&"game.save_failed")))
	_hint.visible = GameState.get_amount(CLICK_RESOURCE).is_zero()
	_refresh()
	_show_load_notices()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not is_instance_valid(_overlay):
		get_viewport().set_input_as_handled()
		_open_settings()


func _refresh() -> void:
	var def := ContentDB.get_resource_def(CLICK_RESOURCE)
	_resource_name.text = tr(str(def.get("name_key", CLICK_RESOURCE)))
	_amount_label.text = LocalizationManager.format_number(GameState.get_amount(CLICK_RESOURCE))
	_per_click.text = tr(&"game.per_click").format({
		"amount": LocalizationManager.format_number(GameState.click_gain(CLICK_RESOURCE)),
	})


func _on_resource_changed(id: String, amount: BigNumber) -> void:
	if id == CLICK_RESOURCE:
		_amount_label.text = LocalizationManager.format_number(amount)


func _on_atom_tapped() -> void:
	GameState.perform_click(CLICK_RESOURCE)
	if not _tapped_once:
		_tapped_once = true
		var tween := _hint.create_tween()
		tween.tween_property(_hint, "modulate:a", 0.0, 0.6)


func _show_load_notices() -> void:
	var offline := GameState.last_offline_result
	if offline == null:
		return
	if offline.status == TimeValidator.Status.CLOCK_ROLLED_BACK:
		Toast.show_message(self, tr(&"game.clock_anomaly"))
	elif offline.credited_sec >= 60:
		Toast.show_message(self, tr(&"game.offline").format({
			"time": LocalizationManager.format_duration(offline.credited_sec),
		}))


func _save() -> void:
	if SaveManager.save_current() == OK:
		Toast.show_message(self, tr(&"game.saved"))


func _back_to_menu() -> void:
	SaveManager.save_current()
	GameState.close_game()
	SceneRouter.goto_main_menu(get_tree())


func _open_settings() -> void:
	if not is_instance_valid(_overlay):
		_overlay = SettingsPanel.open_overlay(self)


func _era_palette() -> String:
	return str(ContentDB.get_era(GameState.current_era_id).get("palette", UiTheme.DEFAULT_PALETTE))


func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = key
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b
