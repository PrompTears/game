extends Node
## SaveSystem — JSON-сохранение GameState (бриф 11.2).
## Сохраняется только GameState.to_dict(); остальное восстанавливается из данных.

const DEFAULT_PATH := "user://save.json"

## Сохранить состояние в JSON. Путь по умолчанию user://save.json.
func save_game(path: String = DEFAULT_PATH) -> bool:
	var snapshot := GameState.to_dict()
	if not GameState.is_valid_snapshot(snapshot):
		return false
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		push_error("SaveSystem.save_game: не удалось открыть %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(snapshot, "\t"))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return false
	var rename_error := DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path))
	if rename_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
		return false
	return true

## Загрузить состояние из JSON и полностью заменить им GameState.
func load_game(path: String = DEFAULT_PATH) -> bool:
	if not FileAccess.file_exists(path):
		push_warning("SaveSystem.load_game: файл не найден: %s" % path)
		return false
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if not (data is Dictionary) or not GameState.is_valid_snapshot(data):
		push_warning("SaveSystem.load_game: некорректное сохранение: %s" % path)
		return false
	GameState.from_dict(data)
	EventBus.state_loaded.emit()
	return true
