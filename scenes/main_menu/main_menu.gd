extends Control
## Main menu: a living planet turning in space, the title and the save slots.
## Presentation only: slots come from SaveManager, the world is a WorldView
## showing a showcase planet (no game state involved).

## World layers shown behind the menu: a grown, inhabited planet.
const SHOWCASE_FLAGS: PackedStringArray = [
	"atoms", "molecules", "dust_cloud", "accretion", "planet_formed", "crust", "atmosphere", "oceans",
	"life_signs", "microbial_mats", "oxygen_sky", "vegetation", "fauna", "settlements", "cities",
	"orbital", "space_station", "moon_base", "galaxy",
]
const SHOWCASE_BIOMES: PackedStringArray = ["coastal_shallows", "forest", "grassland", "wetlands", "forest", "desert", "highlands"]
const FADE_SEC: float = 1.2

var _world: WorldView
var _slot_list: VBoxContainer
var _overlay: Control
var _ui: Control
var _roomy: Array[Control] = [] ## Hidden when the screen is too short for them.


func _ready() -> void:
	theme = UiTheme.build("colonization")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var palette := UiTheme.palette("colonization")

	_world = WorldView.new()
	add_child(_world)
	_world.set_effects_enabled(SettingsManager.effects_enabled)
	_world.set_motion_enabled(SettingsManager.motion_enabled())
	var flags := {}
	for f in SHOWCASE_FLAGS:
		flags[f] = true
	_world.set_planet(ContentDB.content.planet(ContentDB.content.starting_planet_id()).get("visual", {}))
	_world.apply_flags(flags, false)
	_world.set_territories(_showcase_territories(), false)
	_world.set_colonies([Color(0.55, 0.95, 0.85), Color(1.0, 0.75, 0.45)] as Array[Color], false)
	_world.set_showcase(1.35, 3.6)

	# Darken the edges and the right side so the text stays readable.
	add_child(_shade(_radial_vignette()))
	add_child(_shade(_side_gradient()))

	_ui = MarginContainer.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(row)
	var left := Control.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.1
	row.add_child(left)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 14)
	right.custom_minimum_size = Vector2(640, 0)
	row.add_child(right)

	var title := Label.new()
	title.name = "Title"
	title.text = "app.title"
	title.theme_type_variation = "HeroTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "app.subtitle"
	subtitle.theme_type_variation = "SubtitleLabel"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_color", Color(palette["accent"], 0.9))
	right.add_child(subtitle)
	_roomy.append(subtitle)
	_roomy.append(_spacer(18))
	right.add_child(_roomy[1])

	_slot_list = VBoxContainer.new()
	_slot_list.add_theme_constant_override("separation", 12)
	right.add_child(_slot_list)
	_roomy.append(_spacer(10))
	right.add_child(_roomy[2])

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 12)
	right.add_child(bottom)
	var settings := _button("menu.settings", _open_settings, "SettingsButton")
	settings.custom_minimum_size = Vector2(180, 46)
	bottom.add_child(settings)
	if not OS.has_feature("mobile"):
		var quit := _button("menu.quit", _quit, "QuitButton")
		quit.custom_minimum_size = Vector2(180, 46)
		bottom.add_child(quit)

	var version := Label.new()
	version.name = "Version"
	version.text = AboutPanel.version_text()
	version.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	version.theme_type_variation = "DimLabel"
	version.size_flags_vertical = Control.SIZE_SHRINK_END
	_ui.add_child(version)
	version.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	get_viewport().size_changed.connect(_fit_margins)
	_fit_margins()
	LocalizationManager.locale_changed.connect(_on_locale_changed)
	SettingsManager.setting_changed.connect(_on_setting_changed)
	_refresh_slots()
	_fade_in(title)
	AudioManager.set_music_mood(MusicSynth.DEFAULT_MOOD)


## Wide margins only where there is height to spare.
func _fit_margins() -> void:
	var roomy := get_viewport_rect().size.y >= 600.0 * SettingsManager.text_scale
	SafeArea.apply_margins(_ui, 48.0 if roomy else 16.0)
	for c in _roomy:
		c.visible = roomy


## Android back button: closes an open dialog first, otherwise leaves the app.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if is_instance_valid(_overlay):
			_overlay.queue_free()
		else:
			get_tree().quit()


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	match key:
		&"effects_enabled", &"reduce_motion":
			_world.set_effects_enabled(SettingsManager.effects_enabled)
			_world.set_motion_enabled(SettingsManager.motion_enabled())
		&"text_scale", &"high_contrast":
			theme = UiTheme.build("colonization")
			_fit_margins()


func _fade_in(title: Control) -> void:
	if not SettingsManager.motion_enabled():
		return
	_ui.modulate.a = 0.0
	var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_ui, "modulate:a", 1.0, FADE_SEC)
	title.pivot_offset = title.size / 2.0
	title.scale = Vector2(0.92, 0.92)
	tw.parallel().tween_property(title, "scale", Vector2.ONE, FADE_SEC * 1.4)


func _showcase_territories() -> Array[Color]:
	var out: Array[Color] = []
	for biome_id in SHOWCASE_BIOMES:
		var c: Array = ContentDB.content.biome(biome_id).get("color", [])
		if c.size() == 3:
			out.append(Color(float(c[0]), float(c[1]), float(c[2])))
	return out


func _on_locale_changed(_code: String) -> void:
	_refresh_slots()


func _refresh_slots() -> void:
	for child in _slot_list.get_children():
		_slot_list.remove_child(child)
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
	panel.name = "Slot%d" % info.slot
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)
	row.add_child(text_col)
	var name_label := Label.new()
	name_label.text = tr(&"menu.slot_title").format({"n": info.slot + 1})
	name_label.add_theme_font_size_override("font_size", UiTheme.font(20))
	text_col.add_child(name_label)
	var detail := Label.new()
	detail.theme_type_variation = "DimLabel"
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
	b.custom_minimum_size = Vector2(0, 42)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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


func _quit() -> void:
	get_tree().quit()


func _confirm(message_key: String, action: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = message_key
	dialog.ok_button_text = "menu.confirm"
	dialog.cancel_button_text = "menu.cancel"
	dialog.confirmed.connect(action)
	dialog.visibility_changed.connect(_on_dialog_visibility.bind(dialog))
	add_child(dialog)
	dialog.popup_centered()


func _on_dialog_visibility(dialog: ConfirmationDialog) -> void:
	if not dialog.visible:
		dialog.queue_free()


func _open_settings() -> void:
	if not is_instance_valid(_overlay):
		_overlay = SettingsPanel.open_overlay(self)


static func _shade(texture: Texture2D) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func _radial_vignette() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0, 0, 0, 0.75))
	g.add_point(0.55, Color(0, 0, 0, 0.1))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.15, 1.15)
	tex.width = 256
	tex.height = 256
	return tex


static func _side_gradient() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0.0, 0.01, 0.02, 0.7))
	g.add_point(0.45, Color(0, 0, 0, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(1, 0)
	tex.width = 256
	tex.height = 4
	return tex


static func _spacer(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c
