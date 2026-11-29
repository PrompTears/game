class_name TavernService
extends RefCounted
## Local shift state. Economy is owned by GameState, never duplicated here.
signal changed

const CONFIG_PATH := "res://data/recipes/tavern_basic.json"
var _rules: Dictionary
var _state: Node
var _tables: Array[float] = [] # -1 = empty; otherwise seconds of patience
var _arrival_left := 0.0
var _pour_left := 0.0
var _ready_beer := false
var _carrying := false
var _running := false
var _served := 0
var _lost := 0

func _init(state: Node, table_count: int) -> void:
	_state = state
	_rules = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	_tables.resize(table_count)
	_tables.fill(-1.0)

func start() -> void:
	_tables.fill(-1.0)
	_arrival_left = 0.0
	_pour_left = 0.0
	_ready_beer = false
	_carrying = false
	_served = 0
	_lost = 0
	_running = true
	advance(0.0)

func stop() -> void:
	_running = false
	_tables.fill(-1.0)
	_pour_left = 0.0
	_ready_beer = false
	_carrying = false
	changed.emit()

func is_running() -> bool:
	return _running

func rules() -> Dictionary:
	return _rules.duplicate(true)

func view() -> Dictionary:
	return {"tables": _tables.duplicate(), "pour_left": _pour_left,
		"beer_ready": _ready_beer, "carrying": _carrying, "served": _served, "lost": _lost,
		"running": _running}

func can_buy() -> bool:
	return _running and _state.get_coins() >= int(_rules.supply_price) and int(_state.get_ingredients().get(_rules.ingredient_id, 0)) < int(_rules.stock_capacity)

func buy() -> bool:
	if not can_buy() or not _state.spend_coins(int(_rules.supply_price)):
		return false
	_state.add_ingredients(_rules.ingredient_id, 1)
	changed.emit()
	return true

func can_pour() -> bool:
	return _running and _pour_left <= 0.0 and not _ready_beer and not _carrying and int(_state.get_ingredients().get(_rules.ingredient_id, 0)) > 0

func pour() -> bool:
	if not can_pour() or not _state.spend_ingredients(_rules.ingredient_id, 1):
		return false
	_pour_left = float(_rules.pour_seconds)
	changed.emit()
	return true

func take() -> bool:
	if not _running or not _ready_beer or _carrying:
		return false
	_ready_beer = false
	_carrying = true
	changed.emit()
	return true

func can_serve(table: int) -> bool:
	return _running and _carrying and table >= 0 and table < _tables.size() and _tables[table] > 0.0

func serve(table: int) -> bool:
	if not can_serve(table):
		return false
	_carrying = false
	_tables[table] = -1.0
	_served += 1
	_state.add_coins(int(_rules.beer_price))
	_state.set_hype(_state.get_hype() + float(_rules.hype_served))
	changed.emit()
	return true

## Advance to successive event boundaries; behavior is independent of frame size.
func advance(seconds: float) -> void:
	if not _running or not is_finite(seconds) or seconds < 0.0 or seconds > 3600.0:
		return
	var remaining := seconds
	while true:
		for i in _tables.size():
			if _tables[i] >= 0.0 and _tables[i] <= 0.0:
				_tables[i] = -1.0
				_lost += 1
				_state.set_hype(_state.get_hype() - float(_rules.hype_lost))
		if _arrival_left <= 0.0:
			var free := _tables.find(-1.0)
			if free >= 0:
				_tables[free] = float(_rules.patience_seconds)
			_arrival_left = float(_rules.arrival_seconds)
		if remaining <= 0.0:
			break
		var step := minf(remaining, _arrival_left)
		if _pour_left > 0.0:
			step = minf(step, _pour_left)
		for patience in _tables:
			if patience > 0.0:
				step = minf(step, patience)
		if _pour_left > 0.0:
			_pour_left = maxf(0.0, _pour_left - step)
			if _pour_left == 0.0:
				_ready_beer = true
		for i in _tables.size():
			if _tables[i] > 0.0:
				_tables[i] = maxf(0.0, _tables[i] - step)
		_arrival_left = maxf(0.0, _arrival_left - step)
		remaining = maxf(0.0, remaining - step)
	changed.emit()
