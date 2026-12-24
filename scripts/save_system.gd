extends RefCounted
class_name SaveSystem

const SAVE_PATH := "user://save.json"

static func save_game(data: Dictionary) -> void:
	data["last_save_time"] = Time.get_unix_time_from_system()
	var json_str := JSON.stringify(data, "\t")
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(json_str)
		file.close()
	else:
		push_error("SaveSystem: cannot open save file for writing")

static func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return {}
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_error("SaveSystem: JSON parse error")
		return {}
	return json.data if json.data is Dictionary else {}

static func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(SAVE_PATH)
