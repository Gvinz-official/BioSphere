extends Control
## Gameplay screen (GDD §13.2): the 3D world with a minimal HUD — resources,
## the current goal, a round research-tree button (bottom right) and a menu
## button (top right). Every other screen (encyclopedia, colonies, the three
## resets, achievements, hints, saving, settings) lives in the in-game menu.
## Presentation only: all rules live in [GameModel] (GameState.model).

const HUD_REFRESH_SEC: float = 0.1
const TUTORIAL_REFRESH_SEC: float = 0.3
## Names listed in one "new entries" toast; the rest are counted.
const MAX_TOAST_ENTRIES: int = 3
const HUD_MARGIN: float = 20.0
## Holding the menu button opens the developer panel (developer mode only).
const DEV_HOLD_SEC: float = 1.5
## Fast tapping raises the tap sound a little, up to this many steps.
const TAP_COMBO_MAX: float = 12.0
const TAP_COMBO_PITCH: float = 0.015

var model: GameModel
var _world: WorldView
var _input: WorldInput
var _hud: Control
var _top_row: Control
var _resources: ResourcePanel
var _goal: GoalPanel
var _tutorial: TutorialBubble
var _per_click: Label
const EVOLUTION_ID: String = "evolution"
const PLANETARY_ID: String = "planetary"
const UNIVERSAL_ID: String = "universal"
## Tutorial events use these view names.
const TUTORIAL_VIEW_NAMES: Dictionary = {"evolution": "prestige", "planets": "planetary"}
## Mode name -> [input action, prestige id or ""] for the screens opened by keys.
const MODE_KEYS: Dictionary = {
	"colonies": InputActions.TOGGLE_COLONIES,
	"planets": InputActions.TOGGLE_PLANETS,
	"universe": InputActions.TOGGLE_UNIVERSE,
	"achievements": InputActions.TOGGLE_ACHIEVEMENTS,
}

## The open full-screen mode (Research, Encyclopedia, Colonies or Prestige view).
var _mode: Control
var _mode_name: String = ""
var _encyclopedia_button: Button
var _new_entries: Array[String] = []
var _evolution_button: Button
var _colonies_button: Button
var _planets_button: Button
var _universe_button: Button
var _achievements_button: Button
var _research_button: IconButton
var _menu_button: IconButton
var _bottom_row: Control
var _menu_layer: Control
var _menu_scroll: ScrollContainer
var _menu_screens_sep: HSeparator
var _overlay: Control
var _dev_panel: DevPanel
var _menu_hold: float = 0.0
var _menu_held: bool = false
var _tutorial_events: Dictionary = {}
var _hud_timer: float = 0.0
var _tutorial_timer: float = 0.0
var _hud_dirty: bool = true
var _palette_name: String = ""
var _banner_queue: Array[PackedStringArray] = []
var _banner_showing: bool = false
var _tap_combo: float = 0.0


func _ready() -> void:
	InputActions.ensure()
	model = GameState.model
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_palette()

	_world = WorldView.new()
	add_child(_world)
	_world.set_effects_enabled(SettingsManager.effects_enabled)
	_world.set_motion_enabled(SettingsManager.motion_enabled())
	_world.apply_flags(model.modifiers.world_flags, false)
	_world.set_territories(_territory_colors(), false)
	_world.set_planet(model.current_planet_def().get("visual", {}))
	_world.set_colonies(_colony_colors(), false)

	_input = WorldInput.new()
	_input.world = _world
	_input.tapped.connect(_on_world_tapped)
	_input.rotated.connect(_on_world_rotated)
	add_child(_input)

	_build_hud()

	model.ticked.connect(_mark_hud_dirty)
	model.resources_changed.connect(_mark_hud_dirty)
	model.research_completed.connect(_on_research_completed)
	model.era_unlocked.connect(_on_era_unlocked)
	model.world_flag_added.connect(_on_world_flag_added)
	model.milestone_reached.connect(_on_milestone)
	model.territory_opened.connect(_on_territory_opened)
	model.entry_discovered.connect(_on_entry_discovered)
	model.prestige_performed.connect(_on_prestige_performed)
	model.colony_founded.connect(_on_colony_founded)
	model.colonies_changed.connect(_on_colonies_changed)
	model.achievement_unlocked.connect(_on_achievement_unlocked)
	model.meta_purchased.connect(_on_meta_purchased)
	SettingsManager.setting_changed.connect(_on_setting_changed)
	LocalizationManager.locale_changed.connect(_on_locale_changed)
	SaveManager.save_failed.connect(_on_save_failed)
	SaveManager.offline_credited.connect(_show_load_notices)
	get_viewport().size_changed.connect(_apply_safe_area)

	_apply_safe_area()
	_refresh_hud()
	_refresh_tutorial()
	_show_load_notices()
	AudioManager.set_music_mood(_era_music())


func _process(delta: float) -> void:
	_tap_combo = maxf(_tap_combo - delta * 4.0, 0.0)
	_track_menu_hold(delta)
	_hud_timer -= delta
	if _hud_dirty and _hud_timer <= 0.0:
		_hud_timer = HUD_REFRESH_SEC
		_hud_dirty = false
		_refresh_hud()
	_tutorial_timer -= delta
	if _tutorial_timer <= 0.0:
		_tutorial_timer = TUTORIAL_REFRESH_SEC
		_refresh_tutorial()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.TOGGLE_RESEARCH):
		get_viewport().set_input_as_handled()
		_toggle_research()
	elif event.is_action_pressed(InputActions.TOGGLE_ENCYCLOPEDIA):
		get_viewport().set_input_as_handled()
		_toggle_encyclopedia()
	elif event.is_action_pressed(InputActions.TOGGLE_EVOLUTION) and _evolution_button.visible:
		get_viewport().set_input_as_handled()
		_toggle_evolution()
	elif _handle_mode_key(event):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(InputActions.OPEN_HINTS) and not _has_overlay():
		get_viewport().set_input_as_handled()
		_open_hints()
	elif event.is_action_pressed(InputActions.TOGGLE_DEV_PANEL) and SettingsManager.developer_mode:
		get_viewport().set_input_as_handled()
		toggle_dev_panel()
	elif event.is_action_pressed(InputActions.TAP_WORLD) and _mode == null and not _has_overlay() \
			and not is_menu_open():
		get_viewport().set_input_as_handled()
		_on_world_tapped(get_viewport_rect().size / 2.0)
	elif event.is_action_pressed("ui_cancel") and not _has_overlay() and _mode == null:
		get_viewport().set_input_as_handled()
		toggle_menu(true)


## Android back button: closes the topmost layer, or opens the menu.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if _has_overlay():
		_overlay.queue_free()
	elif is_instance_valid(_dev_panel):
		close_dev_panel()
	elif _mode is ResearchView and (_mode as ResearchView).is_map_open():
		(_mode as ResearchView).toggle_map()
	elif _mode != null:
		_close_mode()
	elif is_menu_open():
		close_menu()
	else:
		toggle_menu()


## Keeps the HUD and open screens clear of notches and system bars (mobile).
func _apply_safe_area() -> void:
	SafeArea.apply_margins(_hud as MarginContainer, HUD_MARGIN)
	if _mode:
		_fit_mode_to_safe_area()


func _fit_mode_to_safe_area() -> void:
	var i := SafeArea.insets(get_viewport())
	_mode.offset_left = i.x
	_mode.offset_top = i.y
	_mode.offset_right = -i.z
	_mode.offset_bottom = -i.w


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = MarginContainer.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		_hud.add_theme_constant_override("margin_" + side, int(HUD_MARGIN))
	add_child(_hud)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(col)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 16)
	col.add_child(top)
	_top_row = top
	_resources = ResourcePanel.new(model)
	_resources.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(_resources)
	var goal_holder := CenterContainer.new()
	goal_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goal_holder.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(goal_holder)
	_goal = GoalPanel.new(model)
	goal_holder.add_child(_goal)
	_menu_button = IconButton.new("menu", 52.0)
	_menu_button.name = "MenuButton"
	_menu_button.tooltip_text = "game.menu_tip"
	_menu_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_menu_button.button_down.connect(_on_menu_button_down)
	_menu_button.pressed.connect(_on_menu_button)
	top.add_child(_menu_button)

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	# Bottom: the tap hint and tutorial in the middle, the research tree at the right.
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("separation", 16)
	col.add_child(bottom)
	_bottom_row = bottom
	var balance := Control.new()
	balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	balance.custom_minimum_size = Vector2(80, 0)
	bottom.add_child(balance)
	var middle := VBoxContainer.new()
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_vertical = Control.SIZE_SHRINK_END
	middle.add_theme_constant_override("separation", 8)
	bottom.add_child(middle)
	_per_click = Label.new()
	_per_click.theme_type_variation = "DimLabel"
	_per_click.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_per_click.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(_per_click)
	var tutorial_holder := CenterContainer.new()
	tutorial_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(tutorial_holder)
	_tutorial = TutorialBubble.new()
	_tutorial.dismissed.connect(_on_tutorial_dismissed)
	tutorial_holder.add_child(_tutorial)
	_research_button = IconButton.new("tree", 80.0)
	_research_button.name = "ResearchButton"
	_research_button.tooltip_text = "game.research_tip"
	_research_button.size_flags_vertical = Control.SIZE_SHRINK_END
	_research_button.pressed.connect(_toggle_research)
	bottom.add_child(_research_button)

	_build_menu()


## The in-game menu: every screen besides research, plus save, settings and exit.
## Built once and shown on top of everything by [method toggle_menu].
func _build_menu() -> void:
	_menu_layer = Control.new()
	_menu_layer.name = "GameMenu"
	_menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_layer.visible = false
	# Drawn above banners and notices that appear while it is open.
	_menu_layer.z_index = 20
	add_child(_menu_layer)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.55)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.gui_input.connect(_on_menu_backdrop_input)
	_menu_layer.add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var title := Label.new()
	title.text = "game.menu_title"
	title.theme_type_variation = "SubtitleLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close := IconButton.new("close", 40.0)
	close.name = "MenuClose"
	close.pressed.connect(close_menu)
	header.add_child(close)
	# The list scrolls when it is taller than the screen (large text or scale).
	_menu_scroll = ScrollContainer.new()
	_menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menu_scroll.follow_focus = true
	box.add_child(_menu_scroll)
	var items := VBoxContainer.new()
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.add_theme_constant_override("separation", 8)
	_menu_scroll.add_child(items)
	_menu_screens_sep = HSeparator.new()
	items.add_child(_menu_screens_sep)
	_encyclopedia_button = _menu_item(items, "game.encyclopedia", _toggle_encyclopedia, "EncyclopediaButton",
			InputActions.TOGGLE_ENCYCLOPEDIA)
	_evolution_button = _menu_item(items, "game.evolution", _toggle_evolution, "EvolutionButton",
			InputActions.TOGGLE_EVOLUTION)
	_colonies_button = _menu_item(items, "game.colonies", _toggle_mode.bind("colonies"), "ColoniesButton",
			InputActions.TOGGLE_COLONIES)
	_planets_button = _menu_item(items, "game.planets", _toggle_mode.bind("planets"), "PlanetsButton",
			InputActions.TOGGLE_PLANETS)
	_universe_button = _menu_item(items, "game.universe", _toggle_mode.bind("universe"), "UniverseButton",
			InputActions.TOGGLE_UNIVERSE)
	_achievements_button = _menu_item(items, "game.achievements", _toggle_mode.bind("achievements"),
			"AchievementsButton", InputActions.TOGGLE_ACHIEVEMENTS)
	items.add_child(HSeparator.new())
	_menu_item(items, "game.help", _open_hints, "HintsButton", InputActions.OPEN_HINTS)
	_menu_item(items, "game.save", _save, "SaveButton")
	_menu_item(items, "game.settings", _open_settings, "SettingsButton")
	_menu_item(items, "game.main_menu", _back_to_menu, "ExitButton")


func _fit_menu() -> void:
	var needed := (_menu_scroll.get_child(0) as Control).get_combined_minimum_size().y
	_menu_scroll.custom_minimum_size.y = minf(needed, get_viewport_rect().size.y - 130.0)


func _menu_item(box: Control, key: String, action: Callable, node_name: String,
		shortcut: StringName = &"") -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = key
	# Arrow keys move between items when the menu was opened from the keyboard.
	b.focus_mode = Control.FOCUS_ALL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 46)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(_on_menu_item.bind(action))
	box.add_child(b)
	# The keyboard shortcut, right-aligned (not on touch devices).
	var key_text := InputActions.key_label(shortcut) if not shortcut.is_empty() else ""
	if not key_text.is_empty() and not OS.has_feature("mobile"):
		var hint := Label.new()
		hint.name = "Shortcut"
		hint.text = key_text
		hint.theme_type_variation = "DimLabel"
		hint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(hint)
		hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	return b


func _on_menu_item(action: Callable) -> void:
	close_menu()
	action.call()


func _on_menu_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		close_menu()


## Opens or closes the in-game menu. Opened from the keyboard, the first item
## takes focus so the arrow keys and Enter work.
func toggle_menu(from_keyboard: bool = false) -> void:
	if _menu_layer.visible:
		close_menu()
	elif not _has_overlay():
		_close_mode()
		close_dev_panel()
		_menu_layer.visible = true
		_fit_menu()
		_menu_layer.move_to_front()
		ScreenFx.pop_in(_menu_layer.get_child(1).get_child(0) as Control, 0.16)
		AudioManager.play("ui_open")
		if from_keyboard:
			for b: Button in [_encyclopedia_button, _evolution_button, _colonies_button, _planets_button,
					_universe_button, _achievements_button]:
				if b.visible:
					b.grab_focus()
					return
			var hints := _menu_layer.find_child("HintsButton", true, false) as Button
			if hints:
				hints.grab_focus()


func close_menu() -> void:
	if _menu_layer.visible:
		AudioManager.play("ui_close")
	_menu_layer.visible = false
	var focused := get_viewport().gui_get_focus_owner()
	if focused and _menu_layer.is_ancestor_of(focused):
		focused.release_focus()


func is_menu_open() -> bool:
	return _menu_layer.visible


func _refresh_hud() -> void:
	_resources.refresh()
	_goal.refresh()
	_per_click.text = tr(&"game.per_click").format({"amount": LocalizationManager.format_number(model.click_gain())})
	_encyclopedia_button.visible = not model.discovered.is_empty()
	_evolution_button.visible = _prestige_visible(EVOLUTION_ID)
	_colonies_button.visible = model.colony_count() > 0
	_planets_button.visible = _prestige_visible(PLANETARY_ID)
	_universe_button.visible = _prestige_visible(UNIVERSAL_ID)
	_achievements_button.visible = not model.achievements.is_empty()
	_menu_screens_sep.visible = _encyclopedia_button.visible or _evolution_button.visible or _colonies_button.visible \
			or _planets_button.visible or _universe_button.visible or _achievements_button.visible
	_research_button.set_highlight(_mode == null and _can_research_something())


func _can_research_something() -> bool:
	for id in model.content.node_ids():
		if model.can_purchase(id):
			return true
	return false


func _mode_button(mode_name: String) -> Button:
	match mode_name:
		"colonies":
			return _colonies_button
		"planets":
			return _planets_button
		"universe":
			return _universe_button
		_:
			return _achievements_button


func _handle_mode_key(event: InputEvent) -> bool:
	for mode_name: String in MODE_KEYS:
		if event.is_action_pressed(MODE_KEYS[mode_name]) and _mode_button(mode_name).visible:
			_toggle_mode(mode_name)
			return true
	return false


func _prestige_visible(prestige_id: String) -> bool:
	return model.is_prestige_unlocked(prestige_id) or int(model.prestige_counts.get(prestige_id, 0)) > 0


func _mark_hud_dirty() -> void:
	_hud_dirty = true


func _refresh_tutorial() -> void:
	_tutorial.show_step(Tutorial.active_step(model, _tutorial_events))


func _on_tutorial_dismissed(step_id: String) -> void:
	model.complete_tutorial_step(step_id)
	_refresh_tutorial()


func _on_locale_changed(_code: String) -> void:
	_mark_hud_dirty()
	_refresh_tutorial()


func _on_save_failed(_slot: int, _err: Error) -> void:
	Toast.show_message(self, tr(&"game.save_failed"))


# --- World ---------------------------------------------------------------------------

func _on_world_tapped(screen_pos: Vector2) -> void:
	var gain := model.click()
	_world.play_tap_bounce()
	_tap_combo = minf(_tap_combo + 1.0, TAP_COMBO_MAX)
	AudioManager.play("tap", 1.0 + _tap_combo * TAP_COMBO_PITCH, 0.04)
	if SettingsManager.effects_enabled and not gain.is_zero():
		var color: Color = UiTheme.palette(_palette_name)["accent_alt"]
		FloatingText.spawn(self, "+" + LocalizationManager.format_number(gain), screen_pos, color)
		ScreenFx.burst(self, screen_pos, color, 8, 110.0)


func _on_world_rotated() -> void:
	_tutorial_events["world_rotated"] = true


func _on_world_flag_added(_flag: String) -> void:
	_world.apply_flags(model.modifiers.world_flags, true)


# --- Progress events -------------------------------------------------------------------

func _on_research_completed(node_id: String, level: int) -> void:
	_mark_hud_dirty()
	_refresh_tutorial()
	var def := model.content.node(node_id)
	# Era and milestone announcements cover key nodes that have those effects.
	if level == 1 and str(def.get("category", "")) == "key" and not _has_effect(def, "unlock_era") \
			and not _has_effect(def, "milestone"):
		AudioManager.play("discovery")
		_announce(tr(&"game.discovery"), tr(StringName(str(def.get("name_key", "")))))
	elif not _has_effect(def, "unlock_era") and not _has_effect(def, "milestone"):
		AudioManager.play("purchase", 1.0, 0.03)


func _on_meta_purchased(_node_id: String, _level: int) -> void:
	AudioManager.play("purchase", 1.0, 0.03)


func _on_era_unlocked(era_id: String) -> void:
	_apply_palette()
	var accent: Color = UiTheme.palette(_palette_name)["accent"]
	AudioManager.play("era")
	AudioManager.set_music_mood(_era_music())
	ScreenFx.flash(self, accent, 0.28, 1.2)
	ScreenFx.burst(self, size / 2.0, accent, 42, 340.0)
	_announce(tr(&"game.new_era"), tr(StringName(model.content.name_key("era", era_id))))
	if _mode_name == "research":
		# Reopen the research screen in the new era's palette.
		_close_mode()
		_open_research()
	SaveManager.save_current()


func _on_milestone(milestone_id: String) -> void:
	AudioManager.play("discovery")
	_announce(tr(&"game.discovery"), tr(StringName("game.milestone." + milestone_id)))
	SaveManager.save_current()


func _on_territory_opened(_index: int, biome_id: String) -> void:
	_world.set_territories(_territory_colors(), true)
	AudioManager.play("territory")
	Toast.show_message(self, tr(&"game.new_territory").format({
		"biome": tr(StringName(model.content.name_key("biome", biome_id)))}))
	_refresh_tutorial()


## Several entries often appear at once (a biome brings many species), so
## everything discovered in one frame shares a single toast.
func _on_entry_discovered(entry_id: String) -> void:
	_mark_hud_dirty()
	if _new_entries.is_empty():
		_announce_entries.call_deferred()
	_new_entries.append(entry_id)


func _announce_entries() -> void:
	AudioManager.play("entry")
	var shown := PackedStringArray()
	for id: String in _new_entries.slice(0, MAX_TOAST_ENTRIES):
		shown.append(tr(StringName(model.content.name_key("entry", id))))
	var text := "%s: %s" % [tr(&"game.encyclopedia"), ", ".join(shown)]
	if _new_entries.size() > MAX_TOAST_ENTRIES:
		text += " " + tr(&"game.entries_more").format({"count": _new_entries.size() - MAX_TOAST_ENTRIES})
	_new_entries.clear()
	Toast.show_message(self, text)


## After a reset the world loses the layers of the reset eras; a planetary
## reset also swaps the planet itself.
func _on_prestige_performed(prestige_id: String, gained: BigNumber) -> void:
	_refresh_everything()
	AudioManager.play("prestige")
	ScreenFx.flash(self, Color(1, 1, 1), 0.4, 1.6)
	var def := model.content.prestige(prestige_id)
	_announce(tr(StringName(str(def.get("name_key", "")))), tr(StringName(str(def.get("done_key", "prestige.done")))).format({
		"amount": LocalizationManager.format_number(gained),
		"currency": tr(StringName(model.content.name_key("resource", str(def.get("currency", "")))))}))
	if not _mode_name.is_empty():
		# Reopen the open screen in the (earlier) era's palette.
		var name_was := _mode_name
		_close_mode()
		_open_mode(name_was)
	_mark_hud_dirty()
	SaveManager.save_current()


func _on_colony_founded(index: int) -> void:
	_world.set_colonies(_colony_colors(), true)
	AudioManager.play("colony")
	Toast.show_message(self, tr(&"game.colony_founded").format({"n": index + 1}))
	_mark_hud_dirty()
	_refresh_tutorial()


func _on_achievement_unlocked(achievement_id: String, tier: int) -> void:
	var def := model.content.achievement(achievement_id)
	var max_tier := Achievements.thresholds(def).size()
	var achievement_name := tr(StringName(str(def.get("name_key", ""))))
	AudioManager.play("achievement")
	if max_tier > 1:
		Toast.show_message(self, tr(&"game.achievement_tier").format({"name": achievement_name, "tier": tier, "max": max_tier}))
	else:
		Toast.show_message(self, tr(&"game.achievement").format({"name": achievement_name}))
	_mark_hud_dirty()


func _on_colonies_changed() -> void:
	_world.set_colonies(_colony_colors(), false)


func _colony_colors() -> Array[Color]:
	var out: Array[Color] = []
	for i in model.colony_count():
		var c: Array = model.content.specialization(model.colony_spec(i)).get("color", [0.7, 0.7, 0.7])
		out.append(Color(float(c[0]), float(c[1]), float(c[2])))
	return out


func _territory_colors() -> Array[Color]:
	var out: Array[Color] = []
	for biome_id in model.territories:
		var c: Array = model.content.biome(biome_id).get("color", [0.5, 0.5, 0.5])
		out.append(Color(float(c[0]), float(c[1]), float(c[2])))
	return out


func _has_effect(def: Dictionary, type: String) -> bool:
	for e: Variant in def.get("effects", []):
		if str((e as Dictionary).get("type", "")) == type:
			return true
	return false


## Banners are shown one at a time so simultaneous events stay readable.
func _announce(kicker: String, title: String) -> void:
	_banner_queue.append(PackedStringArray([kicker, title]))
	if not _banner_showing:
		_show_next_banner()


func _show_next_banner() -> void:
	if _banner_queue.is_empty():
		_banner_showing = false
		return
	_banner_showing = true
	var next: PackedStringArray = _banner_queue.pop_front()
	var banner := Banner.announce(self, next[0], next[1], SettingsManager.effects_enabled)
	banner.finished.connect(_show_next_banner)


func _apply_palette() -> void:
	var era := model.current_era()
	_palette_name = str(model.content.era(era).get("palette", UiTheme.DEFAULT_PALETTE))
	theme = UiTheme.build(_palette_name)


func _era_music() -> String:
	return str(model.content.era(model.current_era()).get("music", MusicSynth.DEFAULT_MOOD))


# --- Full-screen modes ----------------------------------------------------------------

func _toggle_research() -> void:
	_toggle_mode("research")


func _toggle_encyclopedia() -> void:
	_toggle_mode("encyclopedia")


func _toggle_evolution() -> void:
	_toggle_mode("evolution")


func _toggle_mode(mode_name: String) -> void:
	if _mode_name == mode_name:
		_close_mode()
	elif not _has_overlay():
		_close_mode()
		_open_mode(mode_name)


func _open_research() -> void:
	_open_mode("research")


func _open_mode(mode_name: String) -> void:
	var palette := UiTheme.palette(_palette_name)
	match mode_name:
		"research":
			var view := ResearchView.new(model, palette)
			view.closed.connect(_close_mode)
			_mode = view
		"encyclopedia":
			var view := EncyclopediaView.new(model, palette)
			view.closed.connect(_close_mode)
			_mode = view
		"evolution":
			var view := PrestigeView.new(model, palette, EVOLUTION_ID)
			view.closed.connect(_close_mode)
			_mode = view
		"planets":
			var view := PrestigeView.new(model, palette, PLANETARY_ID)
			view.name = "PlanetsView"
			view.closed.connect(_close_mode)
			_mode = view
		"colonies":
			var view := ColoniesView.new(model, palette)
			view.closed.connect(_close_mode)
			_mode = view
		"universe":
			var view := PrestigeView.new(model, palette, UNIVERSAL_ID)
			view.name = "UniverseView"
			view.closed.connect(_close_mode)
			_mode = view
		"achievements":
			var view := AchievementsView.new(model, palette)
			view.closed.connect(_close_mode)
			_mode = view
		_:
			return
	close_dev_panel()
	_mode_name = mode_name
	add_child(_mode)
	_mode.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fit_mode_to_safe_area()
	ScreenFx.pop_in(_mode)
	# Tutorial events use the original view names.
	_tutorial_events["view_opened:" + str(TUTORIAL_VIEW_NAMES.get(mode_name, mode_name))] = true
	# Keep tutorial hints visible above the screen; screens have their own
	# header, so the HUD's top row steps aside.
	_hud.move_to_front()
	var toasts := get_node_or_null(Toast.STACK_NAME)
	if toasts:
		toasts.move_to_front()
	_top_row.visible = false
	_per_click.visible = false
	_research_button.visible = false
	_refresh_tutorial()


func _close_mode() -> void:
	if _mode:
		_mode.queue_free()
		_mode = null
	_mode_name = ""
	_top_row.visible = true
	_per_click.visible = true
	_research_button.visible = true


# --- Developer panel ---------------------------------------------------------------------

func _on_menu_button_down() -> void:
	_menu_hold = 0.0
	_menu_held = false


func _on_menu_button() -> void:
	if not _menu_held:
		toggle_menu()


## The way in on a phone, where there is no F12.
func _track_menu_hold(delta: float) -> void:
	if _menu_held or not SettingsManager.developer_mode or not _menu_button.button_pressed:
		return
	_menu_hold += delta
	if _menu_hold >= DEV_HOLD_SEC:
		_menu_held = true
		toggle_dev_panel()


func toggle_dev_panel() -> void:
	if is_instance_valid(_dev_panel):
		close_dev_panel()
		return
	if _has_overlay():
		return
	close_menu()
	_close_mode()
	_dev_panel = DevPanel.new(model)
	_dev_panel.closed.connect(close_dev_panel)
	_dev_panel.state_changed.connect(_refresh_everything)
	_dev_panel.restored.connect(_on_dev_restored)
	add_child(_dev_panel)
	var i := SafeArea.insets(get_viewport())
	_dev_panel.offset_top = i.y
	_dev_panel.offset_right = -i.z
	_dev_panel.offset_left = -i.z - DevPanel.WIDTH
	_dev_panel.offset_bottom = -i.w


func close_dev_panel() -> void:
	if is_instance_valid(_dev_panel):
		_dev_panel.queue_free()
	_dev_panel = null


## Redraws the world, palette and HUD for the current state of the model.
func _refresh_everything() -> void:
	_world.set_planet(model.current_planet_def().get("visual", {}))
	_world.apply_flags(model.modifiers.world_flags, false)
	_world.set_territories(_territory_colors(), false)
	_world.set_colonies(_colony_colors(), false)
	_apply_palette()
	AudioManager.set_music_mood(_era_music())
	_refresh_hud()
	_refresh_tutorial()


func _on_dev_restored() -> void:
	close_dev_panel()
	_refresh_everything()
	Toast.show_message(self, tr(&"dev.restored"))


# --- Overlays --------------------------------------------------------------------------

func _has_overlay() -> bool:
	return is_instance_valid(_overlay)


func _open_settings() -> void:
	if not _has_overlay():
		_overlay = SettingsPanel.open_overlay(self)


func _open_hints() -> void:
	if _has_overlay():
		return
	var lines := PackedStringArray()
	for step in model.content.tutorial_steps():
		var id := str(step.get("id", ""))
		if model.tutorial_done.has(id) or id == _tutorial.current_step():
			lines.append("• " + tr(StringName(str(step.get("text_key", "")))))
	if lines.is_empty():
		lines.append(tr(&"game.no_hints"))
	_overlay = DialogPanel.open(self, tr(&"game.help"), lines, tr(&"settings.close"))


func _show_load_notices() -> void:
	var offline := GameState.last_offline_result
	if offline == null:
		return
	if offline.status == TimeValidator.Status.CLOCK_ROLLED_BACK:
		Toast.show_message(self, tr(&"game.clock_anomaly"))
		return
	if offline.credited_sec < 60:
		return
	var lines := PackedStringArray()
	lines.append(tr(&"offline.time").format({
		"time": LocalizationManager.format_duration(offline.credited_sec),
		"percent": roundi(model.modifiers.offline_efficiency * 100.0),
		"cap": LocalizationManager.format_duration(model.modifiers.offline_cap_sec),
	}))
	var gains := GameState.last_offline_gains
	if gains.is_empty():
		lines.append(tr(&"offline.nothing"))
	for id in model.content.resource_ids():
		if gains.has(id):
			lines.append("+%s  %s" % [LocalizationManager.format_number(gains[id]),
				tr(StringName(model.content.name_key("resource", id)))])
	_overlay = DialogPanel.open(self, tr(&"offline.title"), lines, tr(&"game.dismiss"))


func _save() -> void:
	if SaveManager.save_current() == OK:
		Toast.show_message(self, tr(&"game.saved"))


func _back_to_menu() -> void:
	SaveManager.save_current()
	GameState.close_game()
	SceneRouter.goto_main_menu(get_tree())


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	match key:
		&"effects_enabled", &"reduce_motion":
			_world.set_effects_enabled(SettingsManager.effects_enabled)
			_world.set_motion_enabled(SettingsManager.motion_enabled())
		&"text_scale", &"high_contrast":
			_apply_palette()
			if not _mode_name.is_empty():
				# Rebuild the open screen with the new text size or contrast.
				var name_was := _mode_name
				_close_mode()
				_open_mode(name_was)
