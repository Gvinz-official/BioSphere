class_name SceneRouter
extends RefCounted
## Central list of top-level scenes and navigation between them. Screens
## change behind a short fade to black unless motion is reduced.

const MAIN_MENU: String = "res://scenes/main_menu/main_menu.tscn"
const GAMEPLAY: String = "res://scenes/gameplay/gameplay.tscn"
const FADE_OUT_SEC: float = 0.22
const FADE_IN_SEC: float = 0.4
const LAYER_NAME: StringName = &"SceneFade"


static func goto_main_menu(tree: SceneTree) -> void:
	_go(tree, MAIN_MENU)


static func goto_gameplay(tree: SceneTree) -> void:
	_go(tree, GAMEPLAY)


static func _go(tree: SceneTree, path: String) -> void:
	# Headless runs (tests) and reduced motion switch at once.
	if not SettingsManager.motion_enabled() or DisplayServer.get_name() == "headless" \
			or tree.root.has_node(NodePath(LAYER_NAME)):
		tree.change_scene_to_file.call_deferred(path)
		return
	var layer := CanvasLayer.new()
	layer.name = LAYER_NAME
	layer.layer = 100
	var rect := ColorRect.new()
	rect.color = Color(0, 0, 0, 0)
	# Swallows input while the screens change.
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(rect)
	tree.root.add_child(layer)
	var tw := layer.create_tween()
	tw.tween_property(rect, "color:a", 1.0, FADE_OUT_SEC)
	tw.tween_callback(tree.change_scene_to_file.bind(path))
	tw.tween_interval(0.05)
	tw.tween_property(rect, "color:a", 0.0, FADE_IN_SEC)
	tw.tween_callback(layer.queue_free)
