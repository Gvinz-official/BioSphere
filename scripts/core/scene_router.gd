class_name SceneRouter
extends RefCounted
## Central list of top-level scenes and navigation between them.

const MAIN_MENU: String = "res://scenes/main_menu/main_menu.tscn"
const GAMEPLAY: String = "res://scenes/gameplay/gameplay.tscn"


static func goto_main_menu(tree: SceneTree) -> void:
	tree.change_scene_to_file.call_deferred(MAIN_MENU)


static func goto_gameplay(tree: SceneTree) -> void:
	tree.change_scene_to_file.call_deferred(GAMEPLAY)
