class_name SaveStorage
extends RefCounted
## File-level save slot storage (GDD §17).
##
## Guarantees:
## - Atomic replace: the new save is written to a temp file, verified by
##   reading it back, and only then swapped in. A valid save is never deleted
##   before its replacement is confirmed.
## - Backup: the previous valid main file is kept as a .bak copy.
## - Integrity: the payload text carries a SHA-256 checksum; damaged or edited
##   files are rejected and the next valid candidate is used.
## - Versioning: payloads are upgraded through [SaveMigrator] on load.

enum LoadStatus {
	OK,
	RESTORED_FROM_BACKUP, ## Main file missing or damaged; a backup/temp copy was used.
	NOT_FOUND,
	CORRUPTED, ## Files exist but none passed validation.
	UNSUPPORTED_VERSION, ## Saved by a newer game version, or migration failed.
}

const FORMAT_ID: String = "biosphere-save"
const MAIN_EXT: String = ".save"
const BACKUP_EXT: String = ".bak"
const TEMP_EXT: String = ".tmp"


class LoadResult:
	var status: LoadStatus = LoadStatus.NOT_FOUND
	var payload: Dictionary = {}
	var schema_version: int = 0
	var source_path: String = ""
	var error: String = ""

	func is_success() -> bool:
		return status == LoadStatus.OK or status == LoadStatus.RESTORED_FROM_BACKUP


class _Envelope:
	var valid: bool = false
	var too_new: bool = false
	var schema_version: int = 0
	var payload: Dictionary = {}
	var error: String = ""


var base_dir: String
var migrator: SaveMigrator


func _init(p_base_dir: String, p_migrator: SaveMigrator) -> void:
	base_dir = p_base_dir
	migrator = p_migrator


func slot_path(slot: int, ext: String = MAIN_EXT) -> String:
	return base_dir.path_join("slot_%d%s" % [slot, ext])


func slot_exists(slot: int) -> bool:
	for ext: String in [MAIN_EXT, BACKUP_EXT, TEMP_EXT]:
		if FileAccess.file_exists(slot_path(slot, ext)):
			return true
	return false


func write_slot(slot: int, payload: Dictionary) -> Error:
	var dir_err := DirAccess.make_dir_recursive_absolute(base_dir)
	if dir_err != OK:
		return dir_err

	var data_text := JSON.stringify(payload, "", true, true)
	var envelope := {
		"format": FORMAT_ID,
		"schema_version": migrator.current_version,
		"checksum": data_text.sha256_text(),
		"data": data_text,
	}
	var tmp := slot_path(slot, TEMP_EXT)
	var main := slot_path(slot, MAIN_EXT)
	var bak := slot_path(slot, BACKUP_EXT)

	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(envelope, "\t"))
	file.flush()
	var write_err := file.get_error()
	file.close()
	if write_err != OK:
		DirAccess.remove_absolute(tmp)
		return write_err

	if not _read_envelope(tmp).valid:
		DirAccess.remove_absolute(tmp)
		return ERR_FILE_CORRUPT

	if FileAccess.file_exists(main):
		if _read_envelope(main).valid:
			# Rotate the confirmed-good main file into the backup position.
			if FileAccess.file_exists(bak):
				var rm_err := DirAccess.remove_absolute(bak)
				if rm_err != OK:
					return rm_err
			var rot_err := DirAccess.rename_absolute(main, bak)
			if rot_err != OK:
				return rot_err
		else:
			# A damaged main file must not overwrite a good backup.
			DirAccess.remove_absolute(main)
	return DirAccess.rename_absolute(tmp, main)


func read_slot(slot: int) -> LoadResult:
	var result := LoadResult.new()
	var main := slot_path(slot, MAIN_EXT)
	var candidates: Array[String] = [main, slot_path(slot, BACKUP_EXT), slot_path(slot, TEMP_EXT)]
	var any_file := false
	var errors := PackedStringArray()

	for path in candidates:
		if not FileAccess.file_exists(path):
			continue
		any_file = true
		var env := _read_envelope(path)
		if env.too_new:
			result.status = LoadStatus.UNSUPPORTED_VERSION
			result.error = env.error
			result.source_path = path
			return result
		if not env.valid:
			errors.append("%s: %s" % [path.get_file(), env.error])
			continue
		var migrated := migrator.migrate(env.payload, env.schema_version)
		if not migrated.ok:
			result.status = LoadStatus.UNSUPPORTED_VERSION
			result.error = migrated.error
			result.source_path = path
			return result
		result.status = LoadStatus.OK if path == main else LoadStatus.RESTORED_FROM_BACKUP
		result.payload = migrated.payload
		result.schema_version = env.schema_version
		result.source_path = path
		result.error = "; ".join(errors)
		return result

	result.status = LoadStatus.CORRUPTED if any_file else LoadStatus.NOT_FOUND
	result.error = "; ".join(errors)
	return result


func delete_slot(slot: int) -> void:
	for ext: String in [MAIN_EXT, BACKUP_EXT, TEMP_EXT]:
		var path := slot_path(slot, ext)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _read_envelope(path: String) -> _Envelope:
	var env := _Envelope.new()
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		env.error = "empty or unreadable"
		return env
	var parsed: Variant = _parse_json(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		env.error = "not a JSON object"
		return env
	var root: Dictionary = parsed
	if root.get("format", "") != FORMAT_ID:
		env.error = "unknown format"
		return env
	var version_v: Variant = root.get("schema_version", 0)
	if typeof(version_v) != TYPE_FLOAT and typeof(version_v) != TYPE_INT:
		env.error = "missing schema version"
		return env
	env.schema_version = int(version_v)
	if env.schema_version > migrator.current_version:
		env.too_new = true
		env.error = "save schema %d is newer than supported %d" % [env.schema_version, migrator.current_version]
		return env
	var data_v: Variant = root.get("data")
	if typeof(data_v) != TYPE_STRING:
		env.error = "missing data"
		return env
	var data_text: String = data_v
	if data_text.sha256_text() != str(root.get("checksum", "")):
		env.error = "checksum mismatch"
		return env
	var payload_v: Variant = _parse_json(data_text)
	if typeof(payload_v) != TYPE_DICTIONARY:
		env.error = "payload is not a JSON object"
		return env
	env.payload = payload_v
	env.valid = true
	return env


## Parses without logging engine errors: damaged files are an expected case.
static func _parse_json(text: String) -> Variant:
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data
