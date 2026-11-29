# CONTRACTS — стабильный API (зафиксирован на M0)

Любая часть игры (сцены, системы, UI, будущая сеть) общается **только** через этот API.
Изменение сигнатур — только с записью в `docs/DECISIONS.md` (AGENTS.md).
Добавлять новые сигналы/методы можно, но со строкой в DECISIONS.md; удалять/менять — нельзя.

## EventBus (`autoload/event_bus.gd`) — только сигналы

```gdscript
signal phase_changed(old_phase: int, new_phase: int)   # значения PhaseManager.Phase
signal day_started(day: int)
signal day_ended(day: int)
signal enemy_killed(enemy_id: String, loot: Dictionary) # M2
signal quok_captured(quok_data: Resource)               # QuokData
signal expedition_finished(result: Dictionary)          # M2
signal resources_changed()
signal heat_changed(value: float)                       # 0..100
signal hype_changed(value: float)                       # 0..100
signal quok_removed(id: String)
signal state_loaded()                                   # успешная загрузка SaveSystem
```

Кто эмитит:
- `phase_changed` — только `GameState.set_phase()` (вызывать через `PhaseManager`).
- `day_started` / `day_ended` — только `PhaseManager` (он владеет циклом дня).
- `resources_changed` — `GameState.add_coins/spend_coins/add_ingredients/spend_ingredients/add_fame`.
- `hype_changed` / `heat_changed` — `GameState.set_hype/set_heat`.
- `quok_captured` — `GameState.add_quok` (см. DECISIONS.md).
- `enemy_killed`, `expedition_finished` — эмитенты появятся на M2.
- `quok_removed` — `GameState.remove_quok` при фактическом удалении.
- `state_loaded` — только `SaveSystem` после успешной замены состояния.
- `set_day`, `from_dict` — намеренно молчат (DECISIONS.md).
- `day_started` после REPORT видит новый день в фазе PREP.

## GameState (`autoload/game_state.gd`) — единственный источник правды

Чтение — только через геттеры. Изменение — только через методы; прямая запись в поля
состояния запрещена (AGENTS.md).

```gdscript
# геттеры
get_day() -> int
get_current_phase() -> int                 # PhaseManager.Phase
get_coins() -> int
get_ingredients() -> Dictionary            # ingredient_id -> int (копия)
get_fame() -> int
get_hype() -> float
get_heat() -> float
get_quoks() -> Array[QuokData]             # независимые снимки ресурсов
get_buffs() -> Array                       # заглушка M0, всегда []

# мутаторы (каждый эмитит соответствующий сигнал EventBus)
add_coins(amount: int) -> void             # только положительное начисление
spend_coins(amount: int) -> bool           # false, если не хватает
add_ingredients(id: String, count: int) -> void
spend_ingredients(id: String, count: int) -> bool
add_fame(amount: int) -> void
set_hype(v: float) -> void                 # клэмп 0..100
set_heat(v: float) -> void                 # клэмп 0..100
add_quok(quok: QuokData) -> void
remove_quok(id: String) -> void

# служебные (см. DECISIONS.md)
set_phase(new_phase: int) -> void          # эмитит phase_changed; звать через PhaseManager
set_day(d: int) -> void                    # day_started/day_ended — за PhaseManager

# сериализация (для SaveSystem); from_dict — полная замена, без сигналов
to_dict() -> Dictionary
from_dict(d: Dictionary) -> void           # некорректный снимок игнорируется
is_valid_snapshot(d: Dictionary) -> bool
```

## PhaseManager (`autoload/phase_manager.gd`) — конечный автомат дня

```gdscript
enum Phase { PREP, EXPEDITION, ALLOCATE, TAVERN, PIT, REPORT }

start_new_game() -> void      # сброс в день 1 / PREP, эмитит day_started(1)
next_phase() -> void          # PREP→…→REPORT→(день+1)→PREP
go_to_phase(p: int) -> void   # принудительный переход (отладка/события)
get_phase_name(p: int) -> String
get_phase_duration(p: int) -> float        # секунды из data/balance.json
```

Название фазы вылазки — `EXPEDITION`. `RAID` в коде — только про облаву власти (бриф 11.2).

## QuokData (`scripts/core/quok_data.gd`) — Resource (бриф 5.2)

`id, name, species, rarity(1..4), hp, atk, def, speed, traits: Array[String],
jobs: Dictionary (job_id -> 0..3), location: enum Location
{ INVENTORY, KITCHEN, WORKER, ARENA_ROSTER, DEAD }`.
Заготовки с TODO: cook (`ingredient_id, quality_value, buff_id`), arena
(`moves, style, popularity`), state (`hp_current, injury, hunger, fatigue, mood`).
Сериализация: `to_dict()`, статический `from_dict(d) -> QuokData`.

## SaveSystem (`autoload/save_system.gd`)

```gdscript
save_game(path: String = "user://save.json") -> bool
load_game(path: String = "user://save.json") -> bool
```

JSON через `GameState.to_dict()/from_dict()`. Некорректный снимок отклоняется без изменения состояния. Сохранение записывается во временный файл перед заменой основного.

## Balance (`scripts/core/balance.gd`) — статический загрузчик data/balance.json

```gdscript
Balance.phase_duration(phase_name: String) -> float
Balance.house_cut() -> float
Balance.bet_cap() -> int
Balance.new_game_state_dict() -> Dictionary
```

Все игровые числа — из `data/balance.json`; в коде их нет (AGENTS.md).

## Правила для UI и систем
- Игровой UI подписывается на сигналы EventBus и читает через геттеры GameState;
  поллить состояние запрещено (исключение — DebugPanel, DECISIONS.md).
- Сцены не хранят собственную копию денег/квоков/фазы.
- Числа фаз: `PhaseManager.Phase`, строковые имена — `get_phase_name()`.
