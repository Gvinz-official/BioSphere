extends TestCase
## Developer panel: tools, the copy of the save, and who can see it.

const DIR: String = "user://test_saves/dev_panel"
const SETTINGS: String = "user://test_dev_settings.cfg"

var _real_storage: SaveStorage
var _real_settings: String
var _game: Control


func before_each() -> void:
	_real_storage = SaveManager.storage
	_real_settings = SettingsManager.settings_path
	SaveManager.storage = SaveStorage.new(DIR, SaveMigrations.create_migrator())
	SettingsManager.settings_path = SETTINGS
	SettingsManager.set_developer_mode(true)
	SaveManager.start_new_game(0)


func after_each() -> void:
	if is_instance_valid(_game):
		_game.queue_free()
	SaveManager.delete_slot(0)
	SaveManager.storage = _real_storage
	SettingsManager.set_developer_mode(false)
	SettingsManager.settings_path = _real_settings
	DirAccess.remove_absolute(SETTINGS)


func _frames(count: int) -> void:
	for i in count:
		await (Engine.get_main_loop() as SceneTree).process_frame


func _open() -> DevPanel:
	_game = (load(SceneRouter.GAMEPLAY) as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_game)
	await _frames(2)
	_press_f12()
	await _frames(2)
	return _game.find_child("DevPanel", true, false) as DevPanel


func _press_f12() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F12
	key.pressed = true
	_game.get_viewport().push_input(key)


func _click(panel: DevPanel, button: String) -> void:
	(panel.find_child(button, true, false) as Button).pressed.emit()


func test_jump_and_restore() -> void:
	var m := GameState.model
	for i in 5:
		m.click()
	var energy := m.amount("interaction_energy").to_serialized()
	var panel := await _open()
	check(panel != null, "F12 opens the panel")
	check((panel.find_child("Restore", true, false) as Button).disabled, "nothing to restore yet")
	var eras := panel.find_child("Eras", true, false) as OptionButton
	eras.select(m.content.era_index("civilization"))
	_click(panel, "GoToEra")
	check_eq(m.current_era(), "civilization")
	check(m.has_flag("vegetation"), "the world has what the skipped eras gave")
	_click(panel, "GiveResources")
	check(not (panel.find_child("Restore", true, false) as Button).disabled)
	SaveManager.save_current()
	SaveManager.load_slot(0)
	check(SaveManager.has_dev_copy(), "the copy outlives a restart")
	_click(panel, "Restore")
	await _frames(2)
	check_eq(m.current_era(), "matter", "progress is back")
	check_eq(m.amount("interaction_energy").to_serialized(), energy)
	check(not SaveManager.has_dev_copy())
	check(_game.find_child("DevPanel", true, false) == null, "the panel closes")


func test_every_button_works() -> void:
	var m := GameState.model
	var panel := await _open()
	for button: String in ["Speed100", "Skip10", "Skip60", "Skip480", "GiveResources", "GivePoints", "ResearchOpen",
			"FinishEras", "DiscoverAll"]:
		_click(panel, button)
	check_eq(GameState.time_scale, 100.0)
	check_eq(m.discovered.size(), m.content.entry_ids().size())
	check(m.amount("evolution_points").gte(BigNumber.from_float(100.0)))
	var last: String = m.content.era_ids()[-1]
	check(DevTools.go_to_era(m, last), "every era can be reached")
	DevTools.finish_eras(m)
	check(m.modifiers.milestones.has("multiverse"), "the campaign can be finished")
	var before := m.territories.size()
	_click(panel, "OpenTerritory")
	check_eq(m.territories.size(), before + 1)
	(panel.find_child("Planets", true, false) as OptionButton).select(m.content.planet_ids().find("nox"))
	_click(panel, "SetPlanet")
	check_eq(m.planet_id, "nox")
	check(m.is_met_here("yeast"), "species take the form of the new planet")
	await _frames(2)
	GameState.close_game()
	check_eq(GameState.time_scale, 1.0, "speed never leaks into another game")
	SaveManager.load_slot(0)


func test_hidden_without_developer_mode() -> void:
	SettingsManager.set_developer_mode(false)
	var panel := await _open()
	check(panel == null, "F12 does nothing")
	_game.call("_on_menu_button_down")
	(_game.get("_menu_button") as BaseButton).set_pressed_no_signal(true)
	_game.call("_track_menu_hold", 5.0)
	check(_game.find_child("DevPanel", true, false) == null, "neither does holding the menu button")
	var overlay := AboutPanel.open_overlay(_game)
	await _frames(2)
	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	for i in AboutPanel.DEV_TAPS:
		overlay.find_children("*", "AboutPanel", true, false)[0].call("_on_title_input", tap)
	check(SettingsManager.developer_mode, "tapping the version turns it on")
	overlay.queue_free()
	await _frames(1)


func test_panel_is_off_by_default_and_not_in_the_menu() -> void:
	var fresh: Node = (load("res://autoload/settings_manager.gd") as GDScript).new()
	check(not bool(fresh.get("developer_mode")), "off in every build")
	fresh.free()
	_game = (load(SceneRouter.GAMEPLAY) as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_game)
	await _frames(2)
	for b in _game.find_child("GameMenu", true, false).find_children("*", "Button", true, false):
		check(not (b as Button).text.begins_with("dev."), "the menu does not give the panel away")


func test_holding_the_menu_button_opens_the_panel() -> void:
	_game = (load(SceneRouter.GAMEPLAY) as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_game)
	await _frames(2)
	var at := (_game.get("_menu_button") as Control).get_global_rect().get_center()
	_mouse(at, true)
	await _frames(1)
	_game.call("_track_menu_hold", 2.0)
	check(is_instance_valid(_game.get("_dev_panel")), "a long press opens it")
	_mouse(at, false)
	await _frames(1)
	check(not bool(_game.call("is_menu_open")), "and the menu stays closed")
	_game.call("close_dev_panel")
	await _frames(2)
	_mouse(at, true)
	await _frames(1)
	_mouse(at, false)
	await _frames(1)
	check(bool(_game.call("is_menu_open")), "a normal press still opens the menu")


func _mouse(at: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = at
	ev.global_position = at
	_game.get_viewport().push_input(ev, true)
