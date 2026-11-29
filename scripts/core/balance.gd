class_name Balance
extends RefCounted
## Небольшой статический загрузчик data/balance.json (бриф 0 п.6, 11.2).
## ВСЕ числа баланса читаются отсюда; в игровой коде хардкод чисел запрещён
## (AGENTS.md). JSON отдаёт числа как float — приводим тип на выходе.

const PATH := "res://data/balance.json"

static var _raw: Dictionary = {}
static var _ok := false

## Ленивая загрузка; при ошибке пишет push_error и возвращает пустой словарь.
static func _ensure_loaded() -> void:
	if _ok or not _raw.is_empty():
		return
	if not FileAccess.file_exists(PATH):
		push_error("Balance: файл не найден: %s" % PATH)
		return
	var text := FileAccess.get_file_as_string(PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_raw = parsed
		_ok = true
	else:
		push_error("Balance: не удалось разобрать JSON: %s" % PATH)

## Длительность фазы в секундах по её имени ("PREP", "EXPEDITION", ...).
static func phase_duration(phase_name: String) -> float:
	_ensure_loaded()
	var phases: Variant = _raw.get("phases", {})
	if phases is Dictionary and phases.has(phase_name):
		return float(phases[phase_name])
	push_error("Balance: фаза '%s' не найдена в %s" % [phase_name, PATH])
	return 0.0

## Доля заведения со ставок (house_cut). TODO(M5): используется BettingPool.
static func house_cut() -> float:
	_ensure_loaded()
	return float(_raw.get("house_cut", 0.0))

## Потолок одной ставки (bet_cap). TODO(M5): используется BettingPool.
static func bet_cap() -> int:
	_ensure_loaded()
	return int(_raw.get("bet_cap", 0))

## Снимок состояния для нового дня 1 (в формате GameState.from_dict).
## day=1 и фаза PREP (0) — структурные значения, не баланс; монеты/слава/Hype/Heat — из JSON.
static func new_game_state_dict() -> Dictionary:
	_ensure_loaded()
	var starting: Variant = _raw.get("starting", {})
	var start: Dictionary = starting if starting is Dictionary else {}
	return {
		"day": 1,
		"phase": 0, # PhaseManager.Phase.PREP
		"coins": int(start.get("coins", 0)),
		"ingredients": {},
		"fame": int(start.get("fame", 0)),
		"hype": float(start.get("hype", 0.0)),
		"heat": float(start.get("heat", 0.0)),
		"quoks": [],
	}
