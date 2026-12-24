extends TestCase

const DIR: String = "user://test_saves/storage"

var storage: SaveStorage


func before_each() -> void:
	_clear()
	storage = SaveStorage.new(DIR, SaveMigrator.new(1))


func after_each() -> void:
	_clear()


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		return
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))


func _write_raw(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_missing_slot_is_not_found() -> void:
	check_eq(storage.read_slot(0).status, SaveStorage.LoadStatus.NOT_FOUND)
	check(not storage.slot_exists(0))


func test_write_then_read_roundtrip() -> void:
	check_eq(storage.write_slot(0, {"a": 1, "nested": {"b": "x"}}), OK)
	var r := storage.read_slot(0)
	check_eq(r.status, SaveStorage.LoadStatus.OK)
	check_eq(int(r.payload["a"]), 1)
	check_eq(r.payload["nested"]["b"], "x")
	check(not FileAccess.file_exists(storage.slot_path(0, SaveStorage.TEMP_EXT)), "temp file removed")


func test_second_write_rotates_backup() -> void:
	storage.write_slot(1, {"v": 1})
	check(not FileAccess.file_exists(storage.slot_path(1, SaveStorage.BACKUP_EXT)), "no backup after first save")
	storage.write_slot(1, {"v": 2})
	check(FileAccess.file_exists(storage.slot_path(1, SaveStorage.BACKUP_EXT)))
	check_eq(int(storage.read_slot(1).payload["v"]), 2)


func test_corrupted_main_restores_from_backup() -> void:
	storage.write_slot(0, {"v": 1})
	storage.write_slot(0, {"v": 2})
	_write_raw(storage.slot_path(0), "{ this is not json")
	var r := storage.read_slot(0)
	check_eq(r.status, SaveStorage.LoadStatus.RESTORED_FROM_BACKUP)
	check_eq(int(r.payload["v"]), 1)


func test_tampered_payload_fails_checksum() -> void:
	storage.write_slot(0, {"energy": 10})
	var text := FileAccess.get_file_as_string(storage.slot_path(0))
	_write_raw(storage.slot_path(0), text.replace("10", "99"))
	var r := storage.read_slot(0)
	check_eq(r.status, SaveStorage.LoadStatus.CORRUPTED, "no backup to fall back to")
	check(r.error.contains("checksum"), "reports checksum: " + r.error)


func test_damaged_main_does_not_overwrite_good_backup() -> void:
	storage.write_slot(0, {"v": 1})
	storage.write_slot(0, {"v": 2})
	_write_raw(storage.slot_path(0), "garbage")
	storage.write_slot(0, {"v": 3})
	check_eq(int(storage.read_slot(0).payload["v"]), 3)
	_write_raw(storage.slot_path(0), "garbage")
	check_eq(int(storage.read_slot(0).payload["v"]), 1, "backup still holds the last good save before damage")


func test_interrupted_first_write_recovers_temp() -> void:
	storage.write_slot(2, {"v": 7})
	DirAccess.rename_absolute(storage.slot_path(2), storage.slot_path(2, SaveStorage.TEMP_EXT))
	var r := storage.read_slot(2)
	check_eq(r.status, SaveStorage.LoadStatus.RESTORED_FROM_BACKUP)
	check_eq(int(r.payload["v"]), 7)


func test_newer_schema_is_unsupported() -> void:
	var newer := SaveStorage.new(DIR, SaveMigrator.new(5))
	newer.write_slot(0, {"v": 1})
	check_eq(storage.read_slot(0).status, SaveStorage.LoadStatus.UNSUPPORTED_VERSION)


func test_older_schema_is_migrated_on_load() -> void:
	SaveStorage.new(DIR, SaveMigrator.new(1)).write_slot(0, {"old_name": 5})
	var upgraded := SaveStorage.new(DIR, SaveMigrator.new(2, {
		1: func(p: Dictionary) -> Dictionary:
			p["new_name"] = p["old_name"]
			p.erase("old_name")
			return p,
	}))
	var r := upgraded.read_slot(0)
	check_eq(r.status, SaveStorage.LoadStatus.OK)
	check_eq(r.schema_version, 1)
	check_eq(int(r.payload["new_name"]), 5)
	check(not r.payload.has("old_name"))


func test_delete_slot_removes_all_files() -> void:
	storage.write_slot(0, {"v": 1})
	storage.write_slot(0, {"v": 2})
	storage.delete_slot(0)
	check(not storage.slot_exists(0))
