extends Node

## JSON save/load, web-safe. No threads, no binary formats.

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1

signal save_failed(message: String)

var _warned_not_persistent: bool = false


func _ready() -> void:
	# Keep receiving close/pause notifications even when the tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()


func save_game() -> bool:
	var payload: Dictionary = {
		"save_version": SAVE_VERSION,
		"saved_at": Time.get_unix_time_from_system(),
		"data": PlayerData.to_dict(),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		save_failed.emit("Could not write %s (error %d)" % [SAVE_PATH, FileAccess.get_open_error()])
		return false
	f.store_string(JSON.stringify(payload, "  "))
	f.close()
	_check_persistence()
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	return load_from_json_text(FileAccess.get_file_as_string(SAVE_PATH))


func load_from_json_text(text: String) -> bool:
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		save_failed.emit("Save data is not valid JSON; keeping current progress.")
		return false
	var payload: Dictionary = parsed
	var data: Dictionary = payload.get("data", {})
	PlayerData.from_dict(migrate(data, int(payload.get("save_version", 0))))
	return true


## Migration stub. Each step upgrades one version forward so old saves never hard-crash.
func migrate(data: Dictionary, from_version: int) -> Dictionary:
	var v: int = from_version
	while v < SAVE_VERSION:
		match v:
			0:
				# Pre-versioned saves: nothing to translate yet, just stamp forward.
				v = 1
			_:
				push_warning("[SaveManager] no migration from version %d; loading as-is" % v)
				return data
	return data


## On web, user:// is IndexedDB and writes are async.
func _check_persistence() -> void:
	if OS.is_userfs_persistent() or _warned_not_persistent:
		return
	_warned_not_persistent = true
	save_failed.emit("Storage is not persistent in this browser session - progress may not be saved.")


# ---------------------------------------------------------------- export / import

func export_save_base64() -> String:
	return Marshalls.utf8_to_base64(JSON.stringify({
		"save_version": SAVE_VERSION,
		"data": PlayerData.to_dict(),
	}))


func import_save_base64(b64: String) -> bool:
	var text: String = Marshalls.base64_to_utf8(b64.strip_edges())
	if text == "":
		save_failed.emit("Import failed: not valid base64.")
		return false
	if not load_from_json_text(text):
		return false
	save_game()
	return true


func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
	PlayerData.reset_to_defaults()
