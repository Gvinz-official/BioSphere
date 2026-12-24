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


func _unmount(node: Node) -> void:
	node.queue_free()
	await _frames(2)


func test_main_menu_lists_slots() -> void:
	SaveManager.start_new_game(1)
	GameState.close_game()
	var menu := _mount(SceneRouter.MAIN_MENU)
	await _frames(3)
	var primary := menu.find_children("Primary", "Button", true, false)
	check_eq(primary.size(), SaveManager.SLOT_COUNT, "one primary action per slot")
	menu.call("_open_settings")
	await _frames(2)
	check(menu.find_children("*", "SettingsPanel", true, false).size() == 1, "settings overlay opens")
	await _unmount(menu)


func test_gameplay_tap_research_and_era_flow() -> void:
	SaveManager.start_new_game(0)
	var m := GameState.model
	var game := _mount(SceneRouter.GAMEPLAY)
	await _frames(3)
	check_eq(game.find_children("*", "WorldView", true, false).size(), 1)
	var input: WorldInput = game.find_children("*", "WorldInput", true, false)[0]
	input.tapped.emit(Vector2(640, 360))
	check_big(m.amount("interaction_energy"), BigNumber.one(), "tap gives energy")

	# Open research, buy through the details panel.
	m.resources["interaction_energy"] = BigNumber.from_float(1000.0)
	game.call("_toggle_research")
	await _frames(3)
	var view: ResearchView = game.find_children("*", "ResearchView", true, false)[0]
	view.select_node("particle_resonance")
	await _frames(2)
	var buy: Button = view.find_child("BuyButton", true, false)
	check(buy != null and not buy.disabled, "buy button enabled")
	if buy:
		buy.pressed.emit()
	check_eq(m.level("particle_resonance"), 1)

	# Jump to the end of the slice: every flag and era change must render.
	m.resources = {}
	for id in m.content.resource_ids():
		m.resources[id] = BigNumber.new(1.0, 30)
	for id in m.content.node_ids():
		while m.can_purchase(id):
			m.purchase(id)
	var guard := 0
	while guard < 20:
		guard += 1
		var bought := false
		for id in m.content.node_ids():
			while m.can_purchase(id):
				bought = m.purchase(id) or bought
		if not bought:
			break
	await _frames(5)
	check(m.has_flag("life_signs"), "reached the end of the slice")
	check_eq(m.current_era(), "abiogenesis")
	await _unmount(game)


func test_locale_switch_updates_hud() -> void:
	var previous := TranslationServer.get_locale()
	SaveManager.start_new_game(0)
	var game := _mount(SceneRouter.GAMEPLAY)
	await _frames(2)
	TranslationServer.set_locale("ru")
	LocalizationManager.locale_changed.emit("ru")
	await _frames(3)
	var found := false
	for l: Node in game.find_children("*", "Label", true, false):
		if (l as Label).text == "Энергия взаимодействий":
			found = true
	check(found, "resource name translated to Russian")
	TranslationServer.set_locale(previous)
	LocalizationManager.locale_changed.emit(previous)
	await _unmount(game)
