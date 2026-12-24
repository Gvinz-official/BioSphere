extends Node
## Save slots, autosave and offline-time bookkeeping (GDD §9.3, §17).
##
## Payload layout:
##   meta: game_version, saved_at_unix, era_id, play_time_sec (for slot lists)
##   game: GameModel.to_dict() (schema v2)
##   time: TimeRecord.to_dict()

signal saved(slot: int)
signal save_failed(slot: int, error: Error)
signal loaded(slot: int, result: SaveStorage.LoadResult)
## Offline time was credited after the app returned from the background.
signal offline_credited

const SAVE_DIR: String = "user://saves"
const SLOT_COUNT: int = 3


class SlotInfo:
	var slot: int = 0
	var status: SaveStorage.LoadStatus = SaveStorage.LoadStatus.NOT_FOUND
	var era_id: String = ""
	var play_time_sec: int = 0
	var saved_at_unix: int = 0

	func has_save() -> bool:
		return status == SaveStorage.LoadStatus.OK or status == SaveStorage.LoadStatus.RESTORED_FROM_BACKUP


## Replaceable in tests to keep real player saves untouched.
var storage: SaveStorage = SaveStorage.new(SAVE_DIR, SaveMigrations.create_migrator())

var _autosave_timer: Timer


func _ready() -> void:
	_autosave_timer = Timer.new()
	_autosave_timer.one_shot = false
	_autosave_timer.wait_time = SettingsManager.autosave_interval_sec
	_autosave_timer.timeout.connect(_on_autosave)
	add_child(_autosave_timer)
	_autosave_timer.start()
	SettingsManager.setting_changed.connect(_on_setting_changed)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST:
			if GameState.is_active():
				save_current()
		NOTIFICATION_APPLICATION_RESUMED:
			resume_from_background()


## Android/iOS: the app was in the background. Time away is offline time and
## goes through [TimeValidator] like a new launch, so it is capped, paid at
## offline efficiency and claimed only once (GDD §9.3). The session clock
## restarts from the system clock, as at launch: a suspended device does not
## advance the monotonic timer.
func resume_from_background() -> void:
	TimeManager.reanchor()
	if not GameState.is_active():
		return
	GameState.discard_frame_time()
	var offline := TimeManager.evaluate_offline(GameState.time_record, GameState.model.modifiers.offline_cap_sec)
	GameState.last_offline_result = offline
	GameState.last_offline_gains = GameState.model.apply_offline(offline.credited_sec)
	GameState.time_record = TimeValidator.commit(GameState.time_record, TimeManager.now_unix(), offline)
	save_current()
	offline_credited.emit()


func save_current() -> Error:
	if not GameState.is_active():
		return ERR_UNCONFIGURED
	return save_slot(GameState.active_slot)


func save_slot(slot: int) -> Error:
	var now := TimeManager.now_unix()
	GameState.time_record = TimeValidator.commit(GameState.time_record, now)
	var payload := {
		"meta": {
			"game_version": str(ProjectSettings.get_setting("application/config/version", "0.0.0")),
			"saved_at_unix": now,
			"era_id": GameState.current_era_id(),
			"play_time_sec": int(GameState.model.play_time_sec),
		},
		"game": GameState.to_dict(),
		"time": GameState.time_record.to_dict(),
	}
	var err := storage.write_slot(slot, payload)
	if err == OK:
		saved.emit(slot)
	else:
		push_error("Save: slot %d failed (%s)" % [slot, error_string(err)])
		save_failed.emit(slot, err)
	return err


## Loads a slot into GameState, evaluates offline time and immediately
## persists the claimed interval so it can never be credited twice.
func load_slot(slot: int) -> SaveStorage.LoadResult:
	var result := storage.read_slot(slot)
	if not result.is_success():
		loaded.emit(slot, result)
		return result

	var game: Variant = result.payload.get("game", {})
	var time_v: Variant = result.payload.get("time", {})
	var record := TimeRecord.from_dict(time_v if typeof(time_v) == TYPE_DICTIONARY else {})
	GameState.load_from_dict(slot, game if typeof(game) == TYPE_DICTIONARY else {}, record)

	# The research-dependent cap is applied inside apply_offline; the validator
	# uses the same cap so the reported credited time matches the payout.
	var offline := TimeManager.evaluate_offline(record, GameState.model.modifiers.offline_cap_sec)
	GameState.last_offline_result = offline
	GameState.last_offline_gains = GameState.model.apply_offline(offline.credited_sec)
	GameState.time_record = TimeValidator.commit(record, TimeManager.now_unix(), offline)

	# Persist the claim; this also rewrites a damaged main file from the backup.
	save_slot(slot)
	loaded.emit(slot, result)
	return result


## Copies kept before the developer panel changes a save, in their own folder.
func _dev_storage() -> SaveStorage:
	return SaveStorage.new(storage.base_dir.path_join("dev"), SaveMigrations.create_migrator())


func has_dev_copy() -> bool:
	return GameState.is_active() and _dev_storage().slot_exists(GameState.active_slot)


## Keeps the running game as it is now, unless a copy already exists: the copy
## is always the state before the first developer change. True when one exists.
func keep_dev_copy() -> bool:
	if not GameState.is_active():
		return false
	return has_dev_copy() or _dev_storage().write_slot(GameState.active_slot, {"game": GameState.to_dict()}) == OK


## Brings the copy back into the slot. Time played or spent away since then
## is not credited.
func restore_dev_copy() -> bool:
	if not GameState.is_active():
		return false
	var slot := GameState.active_slot
	var result := _dev_storage().read_slot(slot)
	if not result.is_success():
		return false
	GameState.load_from_dict(slot, result.payload.get("game", {}), GameState.time_record)
	if save_slot(slot) != OK:
		return false
	_dev_storage().delete_slot(slot)
	return true


func start_new_game(slot: int) -> Error:
	storage.delete_slot(slot)
	_dev_storage().delete_slot(slot)
	GameState.new_game(slot)
	return save_slot(slot)


func delete_slot(slot: int) -> void:
	if GameState.active_slot == slot:
		GameState.close_game()
	storage.delete_slot(slot)
	_dev_storage().delete_slot(slot)


func slot_info(slot: int) -> SlotInfo:
	var info := SlotInfo.new()
	info.slot = slot
	var result := storage.read_slot(slot)
	info.status = result.status
	if result.is_success():
		var meta_v: Variant = result.payload.get("meta", {})
		var meta: Dictionary = meta_v if typeof(meta_v) == TYPE_DICTIONARY else {}
		info.era_id = str(meta.get("era_id", ""))
		info.play_time_sec = int(meta.get("play_time_sec", 0))
		info.saved_at_unix = int(meta.get("saved_at_unix", 0))
	return info


func list_slots() -> Array[SlotInfo]:
	var out: Array[SlotInfo] = []
	for i in SLOT_COUNT:
		out.append(slot_info(i))
	return out


func _on_autosave() -> void:
	if GameState.is_active():
		save_current()


func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == &"autosave_interval_sec":
		_autosave_timer.wait_time = float(value)
