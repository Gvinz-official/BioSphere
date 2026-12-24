extends TestCase
## Instantiates each top-level scene for a few frames to catch runtime errors
## in UI construction. Uses a temporary save directory.

const DIR: String = "user://test_saves/smoke"

var _real_storage: SaveStorage


func before_each() -> void:
	_real_storage = SaveManager.storage
	SaveManager.storage = SaveStorage.new(DIR, SaveMigrations.create_migrator())


func after_each() -> void:
	for i in SaveManager.SLOT_COUNT:
		SaveManager.storage.delete_slot(i)
	SaveManager.storage = _real_storage
	GameState.close_game()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _mount(path: String) -> Node:
	var scene: PackedScene = load(path)
	var node := scene.instantiate()
	_tree().root.add_child(node)
	return node


func _frames(count: int) -> void:
	for i in count:
		await _tree().process_frame


func test_main_menu_lists_slots() -> void:
	SaveManager.start_new_game(1)
	GameState.close_game()
	var menu := _mount(SceneRouter.MAIN_MENU)
	await _frames(3)
	var continue_buttons := menu.find_children("Primary", "Button", true, false)
	check_eq(continue_buttons.size(), SaveManager.SLOT_COUNT, "one primary action per slot")
	menu.call("_open_settings")
	await _frames(2)
	check(menu.find_children("*", "SettingsPanel", true, false).size() == 1, "settings overlay opens")
	menu.queue_free()
	await _frames(1)


func test_gameplay_tap_updates_resource() -> void:
	SaveManager.start_new_game(0)
	var game := _mount(SceneRouter.GAMEPLAY)
	await _frames(3)
	var atoms := game.find_children("*", "AtomView", true, false)
	check_eq(atoms.size(), 1)
	if atoms.size() == 1:
		(atoms[0] as AtomView).tapped.emit()
		(atoms[0] as AtomView).tapped.emit()
	check_big(GameState.get_amount("interaction_energy"), BigNumber.from_float(2.0))
	await _frames(2)
	game.queue_free()
	await _frames(1)


func test_locale_switch_updates_texts() -> void:
	var previous := SettingsManager.locale
	SaveManager.start_new_game(0)
	var game := _mount(SceneRouter.GAMEPLAY)
	await _frames(2)
	TranslationServer.set_locale("ru")
	LocalizationManager.locale_changed.emit("ru")
	await _frames(1)
	var labels := game.find_children("*", "Label", true, false)
	var found := false
	for l: Node in labels:
		if (l as Label).text == "Энергия взаимодействий":
			found = true
	check(found, "resource name translated to Russian")
	TranslationServer.set_locale(previous)
	game.queue_free()
	await _frames(1)
