extends Node
## Entry scene: checks content integrity, then opens the main menu.


func _ready() -> void:
	InputActions.ensure()
	await get_tree().process_frame
	if not ContentDB.is_valid():
		var label := Label.new()
		label.text = "boot.content_error"
		label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		var layer := CanvasLayer.new()
		layer.add_child(label)
		add_child(layer)
		return
	SceneRouter.goto_main_menu(get_tree())
