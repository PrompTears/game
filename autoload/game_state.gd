extends Node
## GameState — единственный источник правды о состоянии (бриф 11.1 п.2, 11.2).
## Правило: менять поля только через методы этого файла (AGENTS.md).
## Каждый изменяющий метод эмитит соответствующий сигнал EventBus
## (контракты — docs/CONTRACTS.md).

## Номер текущего дня, начинается с 1.
var day: int = 1
## Текущая фаза дня, значение PhaseManager.Phase (PREP = 0).
var current_phase: int = 0
## Монеты (ресурс 1 из трёх, бриф 5.3).
var coins: int = 0
## Склад ингредиентов: ingredient_id -> количество (int). (Ресурс 2.)
var ingredients: Dictionary = {}
## Слава заведения (ресурс 3).
var fame: int = 0
## Накал зала, 0..100 (счётчик, не ресурс).
var hype: float = 0.0
## Внимание власти, 0..100 (счётчик, не ресурс).
var heat: float = 0.0
## Все квоки заведения.
var quoks: Array[QuokData] = []

# --- Геттеры ------------------------------------------------------------------
# Чтение состояния — только через геттеры.

func get_day() -> int:
	return day

## Текущая фаза, значение PhaseManager.Phase.
func get_current_phase() -> int:
	return current_phase

func get_coins() -> int:
	return coins

## Склад: ingredient_id -> количество. Возвращает копию.
func get_ingredients() -> Dictionary:
	return ingredients.duplicate(true)

func get_fame() -> int:
	return fame

func get_hype() -> float:
	return hype

func get_heat() -> float:
	return heat

## Независимые снимки квоков: менять состояние можно только через GameState.
func get_quoks() -> Array[QuokData]:
	var copies: Array[QuokData] = []
	for quok in quoks:
		copies.append(QuokData.from_dict(quok.to_dict()))
	return copies

## Активные баффы. Заглушка M0: всегда пусто. TODO(M4): бафф-блюда и кабаре.
func get_buffs() -> Array:
	return []

# --- Монеты -------------------------------------------------------------------

func add_coins(amount: int) -> void:
	if amount <= 0 or amount > MAX_SAVE_INT - coins:
		return
	coins += amount
	EventBus.resources_changed.emit()

## False, если монет не хватает (состояние не меняется).
func spend_coins(amount: int) -> bool:
	if amount <= 0 or coins < amount:
		return false
	coins -= amount
	EventBus.resources_changed.emit()
	return true

# --- Ингредиенты ----------------------------------------------------------------

func add_ingredients(id: String, count: int) -> void:
	if id.strip_edges().is_empty() or count <= 0:
		return
	var have := int(ingredients.get(id, 0))
	if count > MAX_SAVE_INT - have:
		return
	ingredients[id] = have + count
	EventBus.resources_changed.emit()

## False, если ингредиента нет или его не хватает. При обнулении запись удаляется.
func spend_ingredients(id: String, count: int) -> bool:
	var have := int(ingredients.get(id, 0))
	if count <= 0 or have < count:
		return false
	have -= count
	if have <= 0:
		ingredients.erase(id)
	else:
		ingredients[id] = have
	EventBus.resources_changed.emit()
	return true

# --- Слава, Hype, Heat -----------------------------------------------------------

func add_fame(amount: int) -> void:
	if amount == 0 or amount > MAX_SAVE_INT - fame:
		return
	fame = maxi(0, fame + amount)
	EventBus.resources_changed.emit()

## Hype с клэмпом 0..100. Эмитит EventBus.hype_changed.
func set_hype(v: float) -> void:
	if not is_finite(v):
		return
	hype = clampf(v, 0.0, 100.0)
	EventBus.hype_changed.emit(hype)

## Heat с клэмпом 0..100. Эмитит EventBus.heat_changed.
func set_heat(v: float) -> void:
	if not is_finite(v):
		return
	heat = clampf(v, 0.0, 100.0)
	EventBus.heat_changed.emit(heat)

# --- Квоки -----------------------------------------------------------------------

## Добавляет квок. Из «сигналов M0» подходящего нет отдельного,
## поэтому эмитится EventBus.quok_captured (см. docs/DECISIONS.md).
func add_quok(quok: QuokData) -> void:
	if quok == null or not _valid_quok(quok.to_dict()):
		return
	for existing in quoks:
		if existing.id == quok.id:
			return
	quoks.append(QuokData.from_dict(quok.to_dict()))
	EventBus.quok_captured.emit(QuokData.from_dict(quok.to_dict()))

## Удаляет квок по id и уведомляет интерфейс.
func remove_quok(id: String) -> void:
	for i in quoks.size():
		if quoks[i].id == id:
			quoks.remove_at(i)
			EventBus.quok_removed.emit(id)
			return
	push_warning("GameState.remove_quok: квок не найден: %s" % id)

# --- Фаза и день -------------------------------------------------------------------
## Добавлены сверх списка M0: фаза и день тоже меняются только через методы
## (принцип брифа 11.1 п.2). См. docs/DECISIONS.md.

## Смена фазы (значение PhaseManager.Phase). Всегда эмитит phase_changed.
func set_phase(new_phase: int) -> void:
	if new_phase < PhaseManager.Phase.PREP or new_phase > PhaseManager.Phase.REPORT:
		return
	var old := current_phase
	current_phase = new_phase
	EventBus.phase_changed.emit(old, new_phase)

## Смена дня. Парные day_started/day_ended эмитит PhaseManager (см. DECISIONS).
func set_day(d: int) -> void:
	if d >= 1 and d <= MAX_SAVE_INT:
		day = d

# --- Сериализация ---------------------------------------------------------------
## to_dict/from_dict — полный снимок/замена состояния (для SaveSystem).
## from_dict сигналов НЕ эмитит (DECISIONS.md).

func to_dict() -> Dictionary:
	var quok_list: Array = []
	for quok in quoks:
		quok_list.append(quok.to_dict())
	return {
		"day": day,
		"phase": current_phase,
		"coins": coins,
		"ingredients": ingredients.duplicate(true),
		"fame": fame,
		"hype": hype,
		"heat": heat,
		"quoks": quok_list,
	}

func from_dict(d: Dictionary) -> void:
	if not is_valid_snapshot(d):
		return
	day = int(d.get("day", 1))
	current_phase = int(d.get("phase", 0))
	coins = int(d.get("coins", 0))
	fame = int(d.get("fame", 0))
	hype = clampf(float(d.get("hype", 0.0)), 0.0, 100.0)
	heat = clampf(float(d.get("heat", 0.0)), 0.0, 100.0)
	ingredients = {}
	var ing: Variant = d.get("ingredients", {})
	if ing is Dictionary:
		for key in ing:
			ingredients[str(key)] = int(ing[key])
	quoks = []
	var quok_list: Variant = d.get("quoks", [])
	if quok_list is Array:
		for quok_data in quok_list:
			if quok_data is Dictionary:
				quoks.append(QuokData.from_dict(quok_data))

## JSON numbers are doubles; keep integers exactly representable after save/load.
const MAX_SAVE_INT := 9007199254740991

func _valid_int(value: Variant, minimum: int, maximum: int = MAX_SAVE_INT) -> bool:
	if not (value is int or value is float):
		return false
	return is_finite(float(value)) and value >= minimum and value <= maximum and floor(float(value)) == float(value)

func _valid_number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum

func _valid_quok(d: Dictionary) -> bool:
	var id: Variant = d.get("id")
	if not id is String or id.strip_edges().is_empty():
		return false
	for key in ["name", "species", "ingredient_id", "buff_id", "style", "injury"]:
		if not d.get(key, "") is String:
			return false
	if not _valid_int(d.get("rarity", 1), 1, 4) or not _valid_int(d.get("location", 0), 0, QuokData.Location.DEAD):
		return false
	if not _valid_int(d.get("hp", 1), 1):
		return false
	for key in ["atk", "def", "speed", "popularity"]:
		if not _valid_int(d.get(key, 1), 0):
			return false
	if not _valid_int(d.get("hp_current", 0), 0, int(d.get("hp", 1))):
		return false
	for key in ["quality_value", "hunger", "fatigue", "mood"]:
		var value: Variant = d.get(key, 0.0)
		if not (value is int or value is float) or not is_finite(float(value)):
			return false
	for key in ["traits", "moves"]:
		var values: Variant = d.get(key, [])
		if not values is Array:
			return false
		for item in values:
			if not item is String:
				return false
	var jobs: Variant = d.get("jobs", {})
	if not jobs is Dictionary:
		return false
	for key in jobs:
		if not key is String or not _valid_int(jobs[key], 0, 3):
			return false
	return true

## Validate the entire snapshot before replacing any live state.
func is_valid_snapshot(d: Dictionary) -> bool:
	if not _valid_int(d.get("day"), 1) or not _valid_int(d.get("phase"), PhaseManager.Phase.PREP, PhaseManager.Phase.REPORT):
		return false
	if not _valid_int(d.get("coins"), 0) or not _valid_int(d.get("fame"), 0):
		return false
	if not _valid_number(d.get("heat"), 0.0, 100.0) or not _valid_number(d.get("hype"), 0.0, 100.0):
		return false
	var stock: Variant = d.get("ingredients")
	if not stock is Dictionary:
		return false
	for key in stock:
		if not key is String or key.strip_edges().is_empty() or not _valid_int(stock[key], 1):
			return false
	var list: Variant = d.get("quoks")
	if not list is Array:
		return false
	var seen := {}
	for entry in list:
		if not entry is Dictionary or not _valid_quok(entry) or seen.has(entry["id"]):
			return false
		seen[entry["id"]] = true
	return true
