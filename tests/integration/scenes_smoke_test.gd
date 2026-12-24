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
	check(input.size.x > 100.0 and input.size.y > 100.0, "the tap layer covers the screen: %s" % input.size)
	# A real click in the middle of the screen, through the GUI, must count.
	var center := game.get_viewport().get_visible_rect().size / 2.0
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = center
	down.global_position = center
	game.get_viewport().push_input(down, true)
	var up: InputEventMouseButton = down.duplicate()
	up.pressed = false
	game.get_viewport().push_input(up, true)
	await _frames(2)
	check_eq(m.total_clicks, 1, "a real click on the world counts")
	var world: WorldView = game.find_children("*", "WorldView", true, false)[0]
	check(world.is_bouncing(), "the world bounces on a tap")
	check_big(m.amount("interaction_energy"), BigNumber.one(), "tap gives energy")
	var research_button: IconButton = game.find_child("ResearchButton", true, false)
	check(research_button != null and research_button.visible, "round research button in the HUD")
	var menu_button: IconButton = game.find_child("MenuButton", true, false)
	menu_button.pressed.emit()
	await _frames(1)
	check(game.call("is_menu_open"), "menu opens")
	(game.find_child("MenuClose", true, false) as Button).pressed.emit()
	check(not game.call("is_menu_open"), "menu closes")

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
	check(m.has_flag("life_signs"), "life appeared")
	for flag: String in ["vegetation", "fauna", "settlements", "cities", "orbital", "launches", "space_station",
			"moon_base", "dyson_swarm", "galaxy", "ring_world", "stellar_engine"]:
		check(m.has_flag(flag), "world shows " + flag)
	check_eq(m.current_era(), "superstructures")
	check(m.modifiers.milestones.has("superstructures"), "campaign complete")
	check_eq(m.colony_count(), 6, "six colonies founded")
	var ach_button: Button = game.find_child("AchievementsButton", true, false)
	await _frames(2)
	check(ach_button.visible, "achievements button shown once something is earned")
	ach_button.pressed.emit()
	await _frames(3)
	var av: AchievementsView = game.find_children("*", "AchievementsView", true, false)[0]
	check(av.find_child("Achievement_galaxy_builder", true, false) != null, "achievements listed")
	check_eq(m.achievement_tier("galaxy_builder"), 1)
	var universe: Button = game.find_child("UniverseButton", true, false)
	check(universe.visible, "universe button shown once the reset is unlocked")
	universe.pressed.emit()
	await _frames(3)
	var uv: PrestigeView = game.find_children("*", "PrestigeView", true, false)[0]
	check_eq(uv.prestige_id, "universal")
	await _unmount(game)


func test_colonies_and_planetary_reset_screens() -> void:
	SaveManager.start_new_game(0)
	var m := GameState.model
	m.resources = {}
	for id in m.content.resource_ids():
		m.resources[id] = BigNumber.new(1.0, 30)
	var guard := 0
	while not m.modifiers.milestones.has("colonies_established") and guard < 60:
		guard += 1
		for id in m.content.node_ids():
			while m.can_purchase(id):
				m.purchase(id)
	m.produced["orbital_industry"] = BigNumber.new(1.0, 10)
	m.resources["evolution_points"] = BigNumber.from_float(7.0)
	m.resources["planetary_points"] = BigNumber.zero()
	var game := _mount(SceneRouter.GAMEPLAY)
	await _frames(3)
	var col_button: Button = game.find_child("ColoniesButton", true, false)
	var planets_button: Button = game.find_child("PlanetsButton", true, false)
	check(col_button.visible, "colonies button shown once colonies exist")
	check(planets_button.visible, "planets button shown once the reset is unlocked")

	col_button.pressed.emit()
	await _frames(3)
	var cv: ColoniesView = game.find_children("*", "ColoniesView", true, false)[0]
	var spec: Button = cv.find_child("Spec_0_science", true, false)
	check(spec != null, "specialization buttons listed")
	if spec:
		spec.pressed.emit()
	check_eq(m.colony_spec(0), "science")

	planets_button.pressed.emit()
	await _frames(3)
	check(game.find_children("*", "ColoniesView", true, false).is_empty(), "one screen at a time")
	var view: PrestigeView = game.find_children("*", "PrestigeView", true, false)[0]
	check_eq(view.prestige_id, "planetary")
	var pick: Button = view.find_child("Planet_crucible", true, false)
	check(pick != null, "unlocked planets can be chosen")
	if pick:
		pick.pressed.emit()
	await _frames(2)
	var gain := m.prestige_gain("planetary")
	check(gain.gt(BigNumber.zero()), "reset is worth something")
	var reset: Button = view.find_child("ResetButton", true, false)
	if reset:
		reset.pressed.emit()
	await _frames(2)
	var confirm: Button = view.find_child("ConfirmResetButton", true, false)
	check(confirm != null, "reset asks for confirmation")
	if confirm:
		confirm.pressed.emit()
	await _frames(3)
	check_eq(m.planet_id, "crucible", "the next run is on the chosen planet")
	check_eq(m.current_era(), "matter", "everything starts again from the atom")
	check(m.amount("evolution_points").is_zero(), "evolution points are reset")
	check_big(m.amount("planetary_points"), gain)
	check_eq(m.colony_count(), 0)
	await _unmount(game)


func test_unknown_world_seed_picker() -> void:
	var m := GameModel.new(ContentDB.content)
	for id in m.content.resource_ids():
		if not bool(m.content.resource(id).get("persistent", false)):
			m.resources[id] = BigNumber.new(1.0, 40)
	for _i in 60:
		for id in m.content.node_ids():
			while m.can_purchase(id):
				m.purchase(id)
	for id in m.content.planet_ids():
		if not m.visited_planets.has(id) and id != "procedural":
			m.visited_planets.append(id)
	m.produced["orbital_industry"] = BigNumber.new(1.0, 9)
	var view := PrestigeView.new(m, UiTheme.palette("colonization"), "planetary")
	_tree().root.add_child(view)
	await _frames(2)
	view.select_planet("procedural")
	await _frames(2)
	var edit: LineEdit = view.find_child("SeedEdit", true, false)
	check(edit != null, "seed field shown for the unknown world")
	edit.text = "4242"
	(view.find_child("SeedApply", true, false) as Button).pressed.emit()
	await _frames(2)
	check_eq(m.next_world_seed, 4242, "typed seed applied")
	check(m.perform_prestige("planetary", "procedural"))
	check_eq(m.world_seed, 4242, "the next run is played on that seed")
	view.queue_free()
	await _frames(1)


func test_encyclopedia_and_evolution_reset_screens() -> void:
	SaveManager.start_new_game(0)
	var m := GameState.model
	m.resources = {}
	for id in m.content.resource_ids():
		m.resources[id] = BigNumber.new(1.0, 30)
	var guard := 0
	while not m.modifiers.milestones.has("sapience") and guard < 50:
		guard += 1
		for id in m.content.node_ids():
			while m.can_purchase(id):
				m.purchase(id)
	m.resources["evolution_points"] = BigNumber.zero()
	m.produced["biomass"] = BigNumber.new(1.0, 9)
	var game := _mount(SceneRouter.GAMEPLAY)
	await _frames(3)
	var enc_button: Button = game.find_child("EncyclopediaButton", true, false)
	var evo_button: Button = game.find_child("EvolutionButton", true, false)
	check(enc_button.visible, "encyclopedia button shown after discoveries")
	check(evo_button.visible, "evolution button shown once the reset is unlocked")

	enc_button.pressed.emit()
	await _frames(3)
	var enc: EncyclopediaView = game.find_children("*", "EncyclopediaView", true, false)[0]
	enc.select_category("microorganisms")
	enc.select_entry("cyanobacteria")
	await _frames(2)
	check(enc.find_child("Entry_cyanobacteria", true, false) != null, "entry listed")

	evo_button.pressed.emit()
	await _frames(3)
	check(game.find_children("*", "EncyclopediaView", true, false).is_empty(), "one screen at a time")
	var view: PrestigeView = game.find_children("*", "PrestigeView", true, false)[0]
	var gain := m.prestige_gain("evolution")
	check(gain.gt(BigNumber.zero()), "reset is worth something")
	var reset: Button = view.find_child("ResetButton", true, false)
	check(reset != null, "reset button shown")
	if reset:
		reset.pressed.emit()
	await _frames(2)
	var confirm: Button = view.find_child("ConfirmResetButton", true, false)
	check(confirm != null, "reset asks for confirmation")
	if confirm:
		confirm.pressed.emit()
	await _frames(3)
	check_eq(int(m.prestige_counts.get("evolution", 0)), 1)
	check_big(m.amount("evolution_points"), gain)
	check_eq(m.current_era(), "abiogenesis", "biology starts again, the planet stays")
	check(m.has_flag("oceans") and not m.has_flag("life_signs"))
	view = game.find_children("*", "PrestigeView", true, false)[0]
	view.select_meta("adaptive_memory")
	await _frames(2)
	var buy: Button = view.find_child("MetaBuyButton", true, false)
	check(buy != null and not buy.disabled, "meta node affordable")
	if buy:
		buy.pressed.emit()
	check_eq(m.meta_level("adaptive_memory"), 1)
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
