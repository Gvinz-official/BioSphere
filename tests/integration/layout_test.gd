extends TestCase
## Layout regression (GDD §22.5): in every language and text size, buttons
## stay on screen and no button or label is cut off. Checks each screen with
## late-game content, when it shows the most.

const DIR: String = "user://test_saves/layout"
const SETTINGS: String = "user://test_saves/layout_settings.cfg"
const TOLERANCE: float = 1.5

var _real_storage: SaveStorage
var _real_settings: String
var _real_locale: String
var _real_size: Vector2i


func before_each() -> void:
	_real_storage = SaveManager.storage
	_real_settings = SettingsManager.settings_path
	_real_locale = SettingsManager.locale
	SaveManager.storage = SaveStorage.new(DIR, SaveMigrations.create_migrator())
	SettingsManager.settings_path = SETTINGS
	_real_size = _root().size


func after_each() -> void:
	SettingsManager.set_text_scale(1.0)
	SettingsManager.set_ui_scale(1.0)
	SettingsManager.set_locale(_real_locale)
	_root().size = _real_size
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	SettingsManager.settings_path = _real_settings
	SettingsManager.load_settings()
	for i in SaveManager.SLOT_COUNT:
		SaveManager.storage.delete_slot(i)
	SaveManager.storage = _real_storage
	GameState.close_game()


func test_desktop_english() -> void:
	await _check_all("en", Vector2i(1280, 720), 1.0, 1.0)


func test_desktop_russian_large_text() -> void:
	await _check_all("ru", Vector2i(1280, 720), 1.3, 1.0)


func test_phone_russian() -> void:
	await _check_all("ru", Vector2i(2400, 1080), 1.0, 1.15)


func test_tablet_russian_large_text() -> void:
	await _check_all("ru", Vector2i(2048, 1536), 1.3, 1.15)


func test_english_large_interface() -> void:
	await _check_all("en", Vector2i(1280, 720), 1.0, 1.25)


func test_russian_largest_everything() -> void:
	await _check_all("ru", Vector2i(1280, 720), 1.3, 1.25)


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _frames(count: int) -> void:
	for i in count:
		await (Engine.get_main_loop() as SceneTree).process_frame


func _check_all(locale: String, size: Vector2i, text_scale: float, ui_scale: float) -> void:
	SettingsManager.set_locale(locale)
	SettingsManager.set_text_scale(text_scale)
	SettingsManager.set_ui_scale(ui_scale)
	_root().size = size
	var context := "%s %s text %s ui %s" % [locale, size, text_scale, ui_scale]
	SaveManager.start_new_game(0)
	var m := GameState.model
	for id in m.content.node_ids():
		m.levels[id] = 1
	m._rebuild()
	m._grow_colonies(1.0)
	m.check_achievements(false)
	SaveManager.save_current()

	var menu := (load(SceneRouter.MAIN_MENU) as PackedScene).instantiate()
	_root().add_child(menu)
	await _frames(3)
	_check_screen(menu, context + " main menu")
	menu.call("_open_settings")
	await _frames(3)
	var settings: Node = menu.find_children("*", "SettingsPanel", true, false)[0]
	_check_screen(settings, context + " settings")
	settings.call("_open_about")
	await _frames(3)
	_check_screen(menu.find_children("*", "AboutPanel", true, false)[0], context + " about")
	menu.queue_free()
	await _frames(2)

	var game := (load(SceneRouter.GAMEPLAY) as PackedScene).instantiate()
	_root().add_child(game)
	await _frames(3)
	_check_screen(game, context + " game")
	game.call("toggle_menu", true)
	await _frames(3)
	_check_screen(game, context + " game menu")
	game.call("toggle_menu", true)
	for mode: String in ["research", "encyclopedia", "evolution", "colonies", "planets", "universe", "achievements"]:
		game.call("_open_mode", mode)
		await _frames(3)
		check(game.get("_mode") != null, "%s: %s opens" % [context, mode])
		_check_screen(game, "%s %s" % [context, mode])
		if mode == "research":
			game.get("_mode").call("toggle_map")
			await _frames(3)
			_check_screen(game, context + " era map")
			(game.find_children("*", "EraMap", true, false)[0] as EraMap).set_filter(EraMap.Filter.OPEN)
			await _frames(3)
			_check_screen(game, context + " search")
		elif mode == "encyclopedia":
			var view: EncyclopediaView = game.get("_mode")
			view.select_category("animals")
			view.select_entry("mammoth")
			await _frames(3)
			_check_screen(game, context + " species")
			# The longest case: a species met on every world.
			var worlds := {}
			for id in GameState.model.content.planet_ids():
				worlds[id] = [0, 0]
			GameState.model.discovered.append("wolf")
			GameState.model.species_worlds["wolf"] = worlds
			view.select_entry("wolf")
			view.select_form("aurelia")
			await _frames(3)
			_check_screen(game, context + " species forms")
		game.call("_close_mode")
		await _frames(2)
	game.call("toggle_dev_panel")
	await _frames(3)
	_check_screen(game, context + " developer panel")
	game.queue_free()
	await _frames(2)


func _check_screen(root: Node, context: String) -> void:
	var screen := (root.get_viewport() as Viewport).get_visible_rect().grow(TOLERANCE)
	for node in root.find_children("*", "Control", true, false):
		var c := node as Control
		if not (c is Button or c is Label) or not c.is_visible_in_tree() or c.size.x <= 0.0:
			continue
		var text := str(c.get("text"))
		var label := c as Label
		if label and label.autowrap_mode == TextServer.AUTOWRAP_OFF and label.clip_text:
			var needed := label.get_theme_font("font").get_string_size(label.tr(text), HORIZONTAL_ALIGNMENT_LEFT, -1,
					label.get_theme_font_size("font_size")).x
			check(needed <= label.size.x + TOLERANCE, "%s: label '%s' is cut off" % [context, label.tr(text)])
		if _in_scroll(c):
			continue
		var rect := c.get_global_rect()
		check(screen.encloses(rect), "%s: '%s' (%s) leaves the screen: %s of %s" % [context, c.tr(text), c.name, rect, screen])


## Scrolled content may lie outside the screen: the player can reach it.
func _in_scroll(c: Control) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false
