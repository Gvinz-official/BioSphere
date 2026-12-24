class_name InputActions
extends RefCounted
## Game input actions, registered in code so bindings live in one place.
## Final key layout is TBD (GDD §14.1).

const TOGGLE_RESEARCH: StringName = &"toggle_research"
const OPEN_HINTS: StringName = &"open_hints"
const TOGGLE_ENCYCLOPEDIA: StringName = &"toggle_encyclopedia"
const TOGGLE_EVOLUTION: StringName = &"toggle_evolution"
const TOGGLE_COLONIES: StringName = &"toggle_colonies"
const TOGGLE_PLANETS: StringName = &"toggle_planets"
const TOGGLE_UNIVERSE: StringName = &"toggle_universe"
const TOGGLE_ACHIEVEMENTS: StringName = &"toggle_achievements"


static func ensure() -> void:
	_add(TOGGLE_RESEARCH, [KEY_TAB, KEY_R])
	_add(OPEN_HINTS, [KEY_H])
	_add(TOGGLE_ENCYCLOPEDIA, [KEY_E])
	_add(TOGGLE_EVOLUTION, [KEY_P])
	_add(TOGGLE_COLONIES, [KEY_C])
	_add(TOGGLE_PLANETS, [KEY_L])
	_add(TOGGLE_UNIVERSE, [KEY_U])
	_add(TOGGLE_ACHIEVEMENTS, [KEY_A])


static func _add(action: StringName, keys: Array[Key]) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)
