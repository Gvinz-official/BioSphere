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
const TOGGLE_DEV_PANEL: StringName = &"toggle_dev_panel"
## Taps the central body from the keyboard (accessibility; no key repeat).
const TAP_WORLD: StringName = &"tap_world"


static func ensure() -> void:
	_add(TOGGLE_RESEARCH, [KEY_TAB, KEY_R])
	_add(OPEN_HINTS, [KEY_H])
	_add(TOGGLE_ENCYCLOPEDIA, [KEY_E])
	_add(TOGGLE_EVOLUTION, [KEY_P])
	_add(TOGGLE_COLONIES, [KEY_C])
	_add(TOGGLE_PLANETS, [KEY_L])
	_add(TOGGLE_UNIVERSE, [KEY_U])
	_add(TOGGLE_ACHIEVEMENTS, [KEY_A])
	_add(TAP_WORLD, [KEY_SPACE])
	_add(TOGGLE_DEV_PANEL, [KEY_F12])


## Display name of the first key bound to [param action] ("" if none).
static func key_label(action: StringName) -> String:
	if not InputMap.has_action(action):
		return ""
	for ev in InputMap.action_get_events(action):
		var key := ev as InputEventKey
		if key:
			return OS.get_keycode_string(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
	return ""


static func _add(action: StringName, keys: Array[Key]) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)
