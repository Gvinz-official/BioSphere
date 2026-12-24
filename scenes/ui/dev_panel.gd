class_name DevPanel
extends PanelContainer
## Developer panel: a drawer at the right edge with testing tools. The game
## keeps running and stays visible beside it. Shown only in developer mode
## (SettingsManager.developer_mode). The first change to a save keeps a copy
## of it, which "restore" brings back (SaveManager.keep_dev_copy).

signal closed
## The run was changed in bulk: the world, palette and buttons must be redrawn.
signal state_changed
signal restored

const WIDTH: float = 400.0
const INFO_REFRESH_SEC: float = 0.5

var model: GameModel

var _info: Label
var _timer: float = 0.0
var _speeds: Array[Button] = []
var _eras: OptionButton
var _planets: OptionButton
var _restore: Button
var _status: Label


func _init(p_model: GameModel) -> void:
	model = p_model


func _ready() -> void:
	name = "DevPanel"
	custom_minimum_size = Vector2(WIDTH, 0)
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -WIDTH
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "dev.title"
	title.theme_type_variation = "SubtitleLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(title)
	var close := IconButton.new("close", 40.0)
	close.name = "DevClose"
	close.pressed.connect(_on_close)
	header.add_child(close)
	_status = _text(root, "")
	_status.name = "DevStatus"

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)

	_section(box, "dev.time")
	var speeds := HFlowContainer.new()
	box.add_child(speeds)
	for speed in DevTools.SPEEDS:
		var b := Button.new()
		b.name = "Speed%d" % int(speed)
		b.text = "×%d" % int(speed)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.toggle_mode = true
		b.pressed.connect(_on_speed.bind(speed))
		speeds.add_child(b)
		_speeds.append(b)
	var skips := HFlowContainer.new()
	box.add_child(skips)
	for minutes: int in [10, 60, 480]:
		var b := _button(skips, "", "Skip%d" % minutes, _on_skip.bind(minutes))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.text = "+" + LocalizationManager.format_duration(minutes * 60)

	_section(box, "dev.resources")
	_button(box, "dev.give_resources", "GiveResources", _on_action.bind("give_resources"))
	_button(box, "dev.give_points", "GivePoints", _on_action.bind("give_points"))

	_section(box, "dev.progress")
	_button(box, "dev.research_open", "ResearchOpen", _on_action.bind("research_open"))
	_button(box, "dev.finish_eras", "FinishEras", _on_action.bind("finish_eras"))
	_eras = _options(box, "Eras")
	_button(box, "dev.go_to_era", "GoToEra", _on_go_to_era)
	_button(box, "dev.open_territory", "OpenTerritory", _on_action.bind("open_territory"))
	_button(box, "dev.discover_all", "DiscoverAll", _on_action.bind("discover_all"))

	_section(box, "dev.planet")
	_planets = _options(box, "Planets")
	_button(box, "dev.set_planet", "SetPlanet", _on_set_planet)

	_section(box, "dev.save")
	_restore = _button(box, "dev.restore", "Restore", _on_restore)

	_section(box, "dev.info")
	_info = _text(box, "")
	_info.name = "DevInfo"
	_info.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

	box.add_child(HSeparator.new())
	_button(box, "dev.turn_off", "TurnOff", _on_turn_off)
	refresh()


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = INFO_REFRESH_SEC
		_info.text = info_text()


func refresh() -> void:
	for i in _speeds.size():
		_speeds[i].set_pressed_no_signal(is_equal_approx(DevTools.SPEEDS[i], GameState.time_scale))
	_restore.disabled = not SaveManager.has_dev_copy()
	_status.text = "dev.copy_kept" if SaveManager.has_dev_copy() else "dev.copy_note"
	_fill(_eras, model.content.era_ids(), "era", model.current_era())
	_fill(_planets, model.content.planet_ids(), "planet", model.planet_id)
	_info.text = info_text()


func info_text() -> String:
	var lines := PackedStringArray([
		"%s  ·  %s" % [AboutPanel.version_text(), Engine.get_version_info()["string"]],
		"FPS %d  ·  %.1f ms" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0],
		"Draw calls %d  ·  objects %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)],
		"Nodes %d  ·  orphans %d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)],
		"Memory %.0f MB  ·  video %.0f MB" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0],
		"%s  ·  %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name()],
		"Quality %s  ·  %s" % [SettingsManager.quality, get_viewport().get_visible_rect().size if is_inside_tree() else Vector2.ZERO],
		"",
		"Era %s  ·  planet %s" % [model.current_era(), model.planet_id],
		"Seed %d  ·  depth %d / %d" % [model.world_seed, model.world_seed_depth, model.world_depth],
		"Nodes researched %d / %d" % [model.levels.size(), model.content.node_ids().size()],
		"Territories %d  ·  colonies %d" % [model.territories.size(), model.colony_count()],
		"Species %d / %d  ·  forms %d" % [model.species_found(), model.content.species_ids().size(), model.forms_found()],
		"Run %s  ·  total %s" % [LocalizationManager.format_duration(int(model.run_time_sec)),
			LocalizationManager.format_duration(int(model.play_time_sec))],
		"Save slot %d  ·  schema %d" % [GameState.active_slot + 1, SaveMigrations.CURRENT_SCHEMA_VERSION],
	])
	return "\n".join(lines)


# --- Actions ------------------------------------------------------------------

## Every change goes through here, so that the copy is always made first.
func _change(action: Callable) -> void:
	if not SaveManager.keep_dev_copy():
		_status.text = "dev.copy_failed"
		return
	action.call()
	state_changed.emit()
	refresh()


func _on_action(action: String) -> void:
	_change(_run_action.bind(action))


func _run_action(action: String) -> void:
	match action:
		"give_resources":
			DevTools.give_resources(model)
		"give_points":
			DevTools.give_points(model)
		"research_open":
			DevTools.research_open(model)
		"finish_eras":
			DevTools.finish_eras(model)
		"open_territory":
			DevTools.open_territory(model)
		"discover_all":
			DevTools.discover_all(model)


func _on_speed(speed: float) -> void:
	_change(GameState.set_time_scale.bind(speed))


func _on_skip(minutes: int) -> void:
	_change(DevTools.skip_time.bind(model, minutes * 60.0))


func _on_go_to_era() -> void:
	_change(DevTools.go_to_era.bind(model, str(_eras.get_selected_metadata())))


func _on_set_planet() -> void:
	_change(DevTools.set_planet.bind(model, str(_planets.get_selected_metadata())))


func _on_restore() -> void:
	if SaveManager.restore_dev_copy():
		restored.emit()


func _on_turn_off() -> void:
	GameState.set_time_scale(1.0)
	SettingsManager.set_developer_mode(false)
	closed.emit()


func _on_close() -> void:
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


# --- Widgets ------------------------------------------------------------------

func _section(box: Control, key: String) -> void:
	var l := Label.new()
	l.text = key
	l.theme_type_variation = "DimLabel"
	box.add_child(l)


func _text(box: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "DimLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	return l


func _button(box: Control, key: String, node_name: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = key
	if box is VBoxContainer:
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.pressed.connect(action)
	box.add_child(b)
	return b


func _options(box: Control, node_name: String) -> OptionButton:
	var o := OptionButton.new()
	o.name = node_name
	o.fit_to_longest_item = false
	o.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(o)
	return o


func _fill(o: OptionButton, ids: Array[String], kind: String, selected: String) -> void:
	o.clear()
	for i in ids.size():
		o.add_item("%d. %s" % [i + 1, tr(StringName(model.content.name_key(kind, ids[i])))])
		o.set_item_metadata(i, ids[i])
		if ids[i] == selected:
			o.select(i)
