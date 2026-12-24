extends Node
## Current playthrough state (GDD §16.3).
##
## Holds what a save slot persists: active era, resource amounts, completed
## research and time checkpoints. Systems (economy, research, ...) change it
## through methods here; UI only reads it and listens to signals.

signal resource_changed(id: String, amount: BigNumber)
signal state_replaced

## Base offline limit before research upgrades. TBD by playtesting (GDD §23 #6).
const BASE_OFFLINE_CAP_SEC: int = 2 * 3600

var active_slot: int = -1
var current_era_id: String = ""
var total_play_time_sec: float = 0.0
var completed_research: Array[String] = []
var unlocked_resources: Array[String] = []
var time_record: TimeRecord = TimeRecord.new()
## Outcome of the offline check done when the slot was loaded (for UI notices).
var last_offline_result: TimeValidator.Result = null

var _resources: Dictionary = {}


func _process(delta: float) -> void:
	if is_active():
		total_play_time_sec += delta


func is_active() -> bool:
	return active_slot >= 0


func new_game(slot: int) -> void:
	_reset()
	active_slot = slot
	var eras := ContentDB.era_ids_ordered()
	current_era_id = eras[0] if not eras.is_empty() else ""
	for id in ContentDB.resource_ids():
		var def := ContentDB.get_resource_def(id)
		_resources[id] = BigNumber.from_variant(def.get("starting_amount", 0))
		if bool(def.get("unlocked_at_start", false)):
			unlocked_resources.append(id)
	state_replaced.emit()


## Clears the session without saving (e.g. returning to the main menu).
func close_game() -> void:
	_reset()
	state_replaced.emit()


func get_amount(id: String) -> BigNumber:
	var v: Variant = _resources.get(id)
	return v if v is BigNumber else BigNumber.zero()


func is_resource_unlocked(id: String) -> bool:
	return unlocked_resources.has(id)


func add_resource(id: String, amount: BigNumber) -> void:
	if amount.is_zero():
		return
	var updated := get_amount(id).add(amount).max_zero()
	_resources[id] = updated
	resource_changed.emit(id, updated)


## Deducts [param amount] only if fully affordable. Returns whether it was spent.
func spend_resource(id: String, amount: BigNumber) -> bool:
	var current := get_amount(id)
	if current.lt(amount):
		return false
	_resources[id] = current.sub(amount).max_zero()
	resource_changed.emit(id, _resources[id])
	return true


## The first active interaction (GDD §4.1, §8.4): a tap on the atom.
func click_gain(id: String) -> BigNumber:
	var def := ContentDB.get_resource_def(id)
	return BigNumber.from_variant(def.get("base_click", 0))


func perform_click(id: String) -> void:
	if is_resource_unlocked(id):
		add_resource(id, click_gain(id))


func offline_cap_sec() -> int:
	return BASE_OFFLINE_CAP_SEC


# --- Serialization ------------------------------------------------------------

func to_dict() -> Dictionary:
	var res := {}
	for id: String in _resources:
		res[id] = (_resources[id] as BigNumber).to_serialized()
	return {
		"current_era_id": current_era_id,
		"total_play_time_sec": total_play_time_sec,
		"resources": res,
		"unlocked_resources": unlocked_resources.duplicate(),
		"completed_research": completed_research.duplicate(),
	}


## Restores from saved data. Unknown IDs (content removed in an update) are
## dropped; resources added by an update start from their defaults.
func load_from_dict(slot: int, data: Dictionary, record: TimeRecord) -> void:
	new_game(slot)
	var era := str(data.get("current_era_id", current_era_id))
	if not ContentDB.get_era(era).is_empty():
		current_era_id = era
	total_play_time_sec = maxf(float(data.get("total_play_time_sec", 0.0)), 0.0)
	var res: Variant = data.get("resources", {})
	if typeof(res) == TYPE_DICTIONARY:
		var res_dict: Dictionary = res
		for id: String in res_dict:
			if not ContentDB.get_resource_def(id).is_empty():
				_resources[id] = BigNumber.from_variant(res_dict[id]).max_zero()
	unlocked_resources = _known_ids(data.get("unlocked_resources", []), ContentDB.get_resource_def)
	for id in ContentDB.resource_ids():
		if bool(ContentDB.get_resource_def(id).get("unlocked_at_start", false)) and not unlocked_resources.has(id):
			unlocked_resources.append(id)
	completed_research = _known_ids(data.get("completed_research", []), ContentDB.get_node_def)
	time_record = record
	state_replaced.emit()


func _reset() -> void:
	active_slot = -1
	current_era_id = ""
	total_play_time_sec = 0.0
	completed_research = []
	unlocked_resources = []
	time_record = TimeRecord.new()
	last_offline_result = null
	_resources = {}


static func _known_ids(value: Variant, lookup: Callable) -> Array[String]:
	var out: Array[String] = []
	if typeof(value) != TYPE_ARRAY:
		return out
	for id: Variant in value:
		var s := str(id)
		var def: Dictionary = lookup.call(s)
		if not def.is_empty() and not out.has(s):
			out.append(s)
	return out
