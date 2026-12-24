class_name InputActions
extends RefCounted
## Game input actions, registered in code so bindings live in one place.
## Final key layout is TBD (GDD §14.1).

const TOGGLE_RESEARCH: StringName = &"toggle_research"
const OPEN_HINTS: StringName = &"open_hints"


static func ensure() -> void:
	_add(TOGGLE_RESEARCH, [KEY_TAB, KEY_R])
	_add(OPEN_HINTS, [KEY_H])


static func _add(action: StringName, keys: Array[Key]) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)
