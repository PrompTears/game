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

## Все квоки. Возвращает копию массива (элементы — те же ресурсы).
func get_quoks() -> Array[QuokData]:
	return quoks.duplicate()

## Активные баффы. Заглушка M0: всегда пусто. TODO(M4): бафф-блюда и кабаре.
func get_buffs() -> Array:
	return []

# --- Монеты -------------------------------------------------------------------

func add_coins(amount: int) -> void:
	if amount == 0:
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
	if count <= 0:
		return
	ingredients[id] = int(ingredients.get(id, 0)) + count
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
	if amount == 0:
		return
	fame += amount
	EventBus.resources_changed.emit()

## Hype с клэмпом 0..100. Эмитит EventBus.hype_changed.
func set_hype(v: float) -> void:
	hype = clampf(v, 0.0, 100.0)
	EventBus.hype_changed.emit(hype)

## Heat с клэмпом 0..100. Эмитит EventBus.heat_changed.
func set_heat(v: float) -> void:
	heat = clampf(v, 0.0, 100.0)
	EventBus.heat_changed.emit(heat)

# --- Квоки -----------------------------------------------------------------------

## Добавляет квок. Из «сигналов M0» подходящего нет отдельного,
## поэтому эмитится EventBus.quok_captured (см. docs/DECISIONS.md).
func add_quok(quok: QuokData) -> void:
	quoks.append(quok)
	EventBus.quok_captured.emit(quok)

## Удаляет квок по id (QuokData.id). Сигнала удаления в контракте M0 нет.
func remove_quok(id: String) -> void:
	for i in quoks.size():
		if quoks[i].id == id:
			quoks.remove_at(i)
			return
	push_warning("GameState.remove_quok: квок не найден: %s" % id)

# --- Фаза и день -------------------------------------------------------------------
## Добавлены сверх списка M0: фаза и день тоже меняются только через методы
## (принцип брифа 11.1 п.2). См. docs/DECISIONS.md.

## Смена фазы (значение PhaseManager.Phase). Всегда эмитит phase_changed.
func set_phase(new_phase: int) -> void:
	var old := current_phase
	current_phase = new_phase
	EventBus.phase_changed.emit(old, new_phase)

## Смена дня. Парные day_started/day_ended эмитит PhaseManager (см. DECISIONS).
func set_day(d: int) -> void:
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
