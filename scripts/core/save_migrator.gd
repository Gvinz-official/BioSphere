class_name SaveMigrator
extends RefCounted
## Upgrades save payloads step by step from an older schema version (GDD §17.1).
##
## Each step is a Callable(payload: Dictionary) -> Dictionary that converts
## version N into version N + 1. Steps must be pure and must not drop data
## they do not understand.


class Result:
	var ok: bool = false
	var payload: Dictionary = {}
	var error: String = ""


var current_version: int
var _steps: Dictionary = {}


## [param steps] maps a source version (int) to the Callable that upgrades it.
func _init(p_current_version: int, steps: Dictionary = {}) -> void:
	current_version = p_current_version
	_steps = steps


func migrate(payload: Dictionary, from_version: int) -> Result:
	var result := Result.new()
	if from_version < 1:
		result.error = "invalid schema version %d" % from_version
		return result
	if from_version > current_version:
		result.error = "save schema %d is newer than supported %d" % [from_version, current_version]
		return result
	var data: Dictionary = payload.duplicate(true)
	var version := from_version
	while version < current_version:
		if not _steps.has(version):
			result.error = "no migration step from schema %d" % version
			return result
		var step: Callable = _steps[version]
		var upgraded: Variant = step.call(data)
		if typeof(upgraded) != TYPE_DICTIONARY:
			result.error = "migration step from schema %d returned %s" % [version, type_string(typeof(upgraded))]
			return result
		data = upgraded
		version += 1
	result.ok = true
	result.payload = data
	return result
