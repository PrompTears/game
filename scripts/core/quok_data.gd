class_name QuokData
extends Resource
## Единая сущность «Квок» (бриф 2 и 5.2). Описывается только данными;
## поведение (M3+) собирается из состояний и компонентов.

## Где квок находится сейчас (бриф 5.2).
enum Location { INVENTORY, KITCHEN, WORKER, ARENA_ROSTER, DEAD }

@export var id: String = ""
@export var name: String = ""
## Вид существа (строка-тип, виды описываются данными: data/quoks/).
@export var species: String = ""
## Редкость 1..4 (правило баланса брифа 5.2).
@export_range(1, 4) var rarity: int = 1

# --- stats (бриф 5.2) ---
@export var hp: int = 1
@export var atk: int = 1
@export var def: int = 1
@export var speed: int = 1

# --- traits (бриф 9.3): 1-2 черты, сами черты — data/traits/*.tres. TODO(M3). ---
@export var traits: Array[String] = []

# --- jobs (бриф 5.2, 9.1): job_id -> уровень навыка 0..3. TODO(M4): JobData. ---
@export var jobs: Dictionary = {}

# --- location ---
@export var location: Location = Location.INVENTORY

# --- cook (бриф 5.2). TODO(M4): кухня, рецепты, бафф-блюда. ---
@export var ingredient_id: String = ""
@export var quality_value: float = 0.0
@export var buff_id: String = ""

# --- arena (бриф 5.2, 5.6). TODO(M5): ArenaSim, ходы-навыки, стили боёв. ---
@export var moves: Array[String] = []
@export var style: String = ""
@export var popularity: int = 0

# --- state (бриф 5.2). TODO(M3+): текущее состояние квока. ---
@export var hp_current: int = 0
@export var injury: String = ""
@export var hunger: float = 0.0
@export var fatigue: float = 0.0
@export var mood: float = 0.0

## Снимок для сохранения (GameState.to_dict / SaveSystem).
func to_dict() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"species": species,
		"rarity": rarity,
		"hp": hp,
		"atk": atk,
		"def": def,
		"speed": speed,
		"traits": traits.duplicate(),
		"jobs": jobs.duplicate(true),
		"location": location,
		"ingredient_id": ingredient_id,
		"quality_value": quality_value,
		"buff_id": buff_id,
		"moves": moves.duplicate(),
		"style": style,
		"popularity": popularity,
		"hp_current": hp_current,
		"injury": injury,
		"hunger": hunger,
		"fatigue": fatigue,
		"mood": mood,
	}

## Восстановление из снимка (числа из JSON приходят float — приводим).
static func from_dict(d: Dictionary) -> QuokData:
	var quok := QuokData.new()
	quok.id = str(d.get("id", ""))
	quok.name = str(d.get("name", ""))
	quok.species = str(d.get("species", ""))
	quok.rarity = clampi(int(d.get("rarity", 1)), 1, 4)
	quok.hp = int(d.get("hp", 1))
	quok.atk = int(d.get("atk", 1))
	quok.def = int(d.get("def", 1))
	quok.speed = int(d.get("speed", 1))
	quok.traits = _to_string_array(d.get("traits", []))
	var jobs_data: Variant = d.get("jobs", {})
	quok.jobs = jobs_data.duplicate(true) if jobs_data is Dictionary else {}
	quok.location = int(d.get("location", Location.INVENTORY))
	quok.ingredient_id = str(d.get("ingredient_id", ""))
	quok.quality_value = float(d.get("quality_value", 0.0))
	quok.buff_id = str(d.get("buff_id", ""))
	quok.moves = _to_string_array(d.get("moves", []))
	quok.style = str(d.get("style", ""))
	quok.popularity = int(d.get("popularity", 0))
	quok.hp_current = int(d.get("hp_current", 0))
	quok.injury = str(d.get("injury", ""))
	quok.hunger = float(d.get("hunger", 0.0))
	quok.fatigue = float(d.get("fatigue", 0.0))
	quok.mood = float(d.get("mood", 0.0))
	return quok

static func _to_string_array(value: Variant) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for item in value:
			result.append(str(item))
	return result
