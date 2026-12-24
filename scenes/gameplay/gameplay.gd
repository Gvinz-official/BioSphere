extends Control
## Gameplay screen (GDD §13.2): the 3D world with a minimal HUD, and full
## screen modes on top of it: research, the encyclopedia, colonies and the
## two prestige screens (evolution, planets). Presentation only: all rules live in [GameModel]
## (GameState.model).

const HUD_REFRESH_SEC: float = 0.1
const TUTORIAL_REFRESH_SEC: float = 0.3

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
var _evolution_button: Button
var _colonies_button: Button
var _planets_button: Button
var _universe_button: Button
var _achievements_button: Button
var _overlay: Control
var _tutorial_events: Dictionary = {}
var _hud_timer: float = 0.0
var _tutorial_timer: float = 0.0
var _hud_dirty: bool = true
var _palette_name: String = ""
var _banner_queue: Array[PackedStringArray] = []
var _banner_showing: bool = false


func _ready() -> void:
	InputActions.ensure()
	model = GameState.model
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_apply_palette()

	_world = WorldView.new()
	add_child(_world)
	_world.set_effects_enabled(SettingsManager.effects_enabled)
	_world.apply_flags(model.modifiers.world_flags, false)
	_world.set_territories(_territory_colors(), false)
	_world.set_planet(model.content.planet(model.planet_id).get("visual", {}))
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
	SettingsManager.setting_changed.connect(_on_setting_changed)
	LocalizationManager.locale_changed.connect(_on_locale_changed)
	SaveManager.save_failed.connect(_on_save_failed)

	_refresh_hud()
	_refresh_tutorial()
	_show_load_notices()


func _process(delta: float) -> void:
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
	elif event.is_action_pressed("ui_cancel") and not _has_overlay() and _mode == null:
		get_viewport().set_input_as_handled()
		_open_settings()


# --- HUD ---------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = MarginContainer.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		_hud.add_theme_constant_override("margin_" + side, 16)
	add_child(_hud)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(col)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 12)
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
	var buttons := VBoxContainer.new()
	buttons.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	buttons.add_theme_constant_override("separation", 6)
	top.add_child(buttons)
	var research_btn := _button("game.research", _toggle_research)
	research_btn.name = "ResearchButton"
	buttons.add_child(research_btn)
	_encyclopedia_button = _button("game.encyclopedia", _toggle_encyclopedia)
	_encyclopedia_button.name = "EncyclopediaButton"
	buttons.add_child(_encyclopedia_button)
	_evolution_button = _button("game.evolution", _toggle_evolution)
	_evolution_button.name = "EvolutionButton"
	buttons.add_child(_evolution_button)
	_colonies_button = _button("game.colonies", _toggle_mode.bind("colonies"))
	_colonies_button.name = "ColoniesButton"
	buttons.add_child(_colonies_button)
	_planets_button = _button("game.planets", _toggle_mode.bind("planets"))
	_planets_button.name = "PlanetsButton"
	buttons.add_child(_planets_button)
	_universe_button = _button("game.universe", _toggle_mode.bind("universe"))
	_universe_button.name = "UniverseButton"
	buttons.add_child(_universe_button)
	_achievements_button = _button("game.achievements", _toggle_mode.bind("achievements"))
	_achievements_button.name = "AchievementsButton"
	buttons.add_child(_achievements_button)
	buttons.add_child(_button("game.help", _open_hints))
	buttons.add_child(_button("game.save", _save))
	buttons.add_child(_button("game.settings", _open_settings))
	buttons.add_child(_button("game.menu", _back_to_menu))

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	_per_click = Label.new()
	_per_click.theme_type_variation = "DimLabel"
	_per_click.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_per_click.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_per_click)

	var bottom := CenterContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bottom)
	_tutorial = TutorialBubble.new()
	_tutorial.dismissed.connect(_on_tutorial_dismissed)
	bottom.add_child(_tutorial)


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
	if SettingsManager.effects_enabled and not gain.is_zero():
		FloatingText.spawn(self, "+" + LocalizationManager.format_number(gain), screen_pos,
			UiTheme.palette(_palette_name)["accent_alt"])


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
		_announce(tr(&"game.discovery"), tr(StringName(str(def.get("name_key", "")))))


func _on_era_unlocked(era_id: String) -> void:
	_apply_palette()
	_announce(tr(&"game.new_era"), tr(StringName(model.content.name_key("era", era_id))))
	if _mode_name == "research":
		# Reopen the research screen in the new era's palette.
		_close_mode()
		_open_research()
	SaveManager.save_current()


func _on_milestone(milestone_id: String) -> void:
	_announce(tr(&"game.discovery"), tr(StringName("game.milestone." + milestone_id)))
	SaveManager.save_current()


func _on_territory_opened(_index: int, biome_id: String) -> void:
	_world.set_territories(_territory_colors(), true)
	Toast.show_message(self, tr(&"game.new_territory").format({
		"biome": tr(StringName(model.content.name_key("biome", biome_id)))}))
	_refresh_tutorial()


func _on_entry_discovered(entry_id: String) -> void:
	_mark_hud_dirty()
	Toast.show_message(self, "%s: %s" % [tr(&"game.encyclopedia"),
		tr(StringName(model.content.name_key("entry", entry_id)))])


## After a reset the world loses the layers of the reset eras; a planetary
## reset also swaps the planet itself.
func _on_prestige_performed(prestige_id: String, gained: BigNumber) -> void:
	_world.set_planet(model.content.planet(model.planet_id).get("visual", {}))
	_world.apply_flags(model.modifiers.world_flags, false)
	_world.set_territories(_territory_colors(), false)
	_world.set_colonies(_colony_colors(), false)
	_apply_palette()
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
	Toast.show_message(self, tr(&"game.colony_founded").format({"n": index + 1}))
	_mark_hud_dirty()
	_refresh_tutorial()


func _on_achievement_unlocked(achievement_id: String, tier: int) -> void:
	var def := model.content.achievement(achievement_id)
	var max_tier := Achievements.thresholds(def).size()
	var achievement_name := tr(StringName(str(def.get("name_key", ""))))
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
	_mode_name = mode_name
	add_child(_mode)
	_mode.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	_refresh_tutorial()


func _close_mode() -> void:
	if _mode:
		_mode.queue_free()
		_mode = null
	_mode_name = ""
	_top_row.visible = true
	_per_click.visible = true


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


func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == &"effects_enabled":
		_world.set_effects_enabled(bool(value))


func _button(key: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = key
	b.add_theme_font_size_override("font_size", 16)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(150, 0)
	b.pressed.connect(action)
	return b
