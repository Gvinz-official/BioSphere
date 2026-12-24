extends Node
## The running playthrough (GDD §16.3).
##
## Wraps one persistent [GameModel] (all rules live there) and drives it with
## a fixed economy step, separate from rendering (GDD §16.6). UI connects to
## [member model] signals once; the model is reset in place on new game/load.

signal state_replaced

## Economy step. Production is integrated in fixed increments; UI listens to
## the model's batched signals instead of polling every frame.
const TICK_SEC: float = 0.1
## A frame hitch longer than this is integrated in one step (no catch-up spiral).
const MAX_CATCHUP_SEC: float = 5.0

var active_slot: int = -1
var model: GameModel
var time_record: TimeRecord = TimeRecord.new()
## Outcome of the offline check done when the slot was loaded (for UI notices).
var last_offline_result: TimeValidator.Result = null
## Resources granted for offline time at load: id -> BigNumber.
var last_offline_gains: Dictionary = {}

## Production speed; only the developer panel changes it, and it is never saved.
var time_scale: float = 1.0

var _accumulator: float = 0.0
var _discard_long_frame: bool = false


func _ready() -> void:
	model = GameModel.new(ContentDB.content)


func _process(delta: float) -> void:
	if not is_active():
		return
	_accumulator += delta
	if _accumulator > MAX_CATCHUP_SEC:
		# On phones a long frame means the app was in the background: that time
		# is credited as offline time on resume, never as online play.
		if not (_discard_long_frame or OS.has_feature("mobile")):
			model.tick(_accumulator)
		_accumulator = 0.0
		_discard_long_frame = false
		return
	_discard_long_frame = false
	while _accumulator >= TICK_SEC:
		model.tick(TICK_SEC * time_scale)
		_accumulator -= TICK_SEC


func set_time_scale(value: float) -> void:
	time_scale = maxf(value, 0.0)


## Drops time gathered before now; the next long frame is not played online.
func discard_frame_time() -> void:
	_accumulator = 0.0
	_discard_long_frame = true


func is_active() -> bool:
	return active_slot >= 0


func new_game(slot: int) -> void:
	_clear_session()
	model.reset()
	active_slot = slot
	state_replaced.emit()


## Clears the session without saving (e.g. returning to the main menu).
func close_game() -> void:
	_clear_session()
	model.reset()
	state_replaced.emit()


func current_era_id() -> String:
	return model.current_era()


func to_dict() -> Dictionary:
	return model.to_dict()


func load_from_dict(slot: int, data: Dictionary, record: TimeRecord) -> void:
	_clear_session()
	model.load_dict(data)
	active_slot = slot
	time_record = record
	state_replaced.emit()


func _clear_session() -> void:
	active_slot = -1
	time_scale = 1.0
	time_record = TimeRecord.new()
	last_offline_result = null
	last_offline_gains = {}
	_accumulator = 0.0
