extends Node
## SaveSystem — JSON-сохранение GameState (бриф 11.2).
## Сохраняется только GameState.to_dict(); остальное восстанавливается из данных.

const DEFAULT_PATH := "user://save.json"

## Сохранить состояние в JSON. Путь по умолчанию user://save.json.
func save_game(path: String = DEFAULT_PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("SaveSystem.save_game: не удалось открыть %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(GameState.to_dict(), "\t"))
	return true

## Загрузить состояние из JSON и полностью заменить им GameState.
func load_game(path: String = DEFAULT_PATH) -> bool:
	if not FileAccess.file_exists(path):
		push_warning("SaveSystem.load_game: файл не найден: %s" % path)
		return false
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if not (data is Dictionary):
		push_error("SaveSystem.load_game: повреждён или не JSON: %s" % path)
		return false
	GameState.from_dict(data)
	return true
