# Яма под трактиром (рабочее название)

Кооп 1–4, 3D, тайкон + вылазки + арена. Движок: **Godot 4.7** (GDScript).
Сейчас собран этап **M0 «Скелет»**: автолоады, цикл фаз дня, отладочная панель.

## Запуск
Открыть папку проекта в Godot 4.7+ (`project.godot`) и нажать Run (F5).
Или из консоли:

```
Godot_v4.7.1-stable_win64.exe --path .
```

## Горячие клавиши (в M0 — только отладка)
- **F1** — следующая фаза дня (PREP → EXPEDITION → ALLOCATE → TAVERN → PIT → REPORT → день+1 → PREP)
- **F2** — показать/скрыть отладочную панель (день, фаза, монеты, ингредиенты, слава, Hype, Heat, квоки + кнопки теста и save/load)

## Headless-проверка M0
```
Godot_v4.7.1-stable_win64_console.exe --headless --path . --quit            # запуск без ошибок
Godot_v4.7.1-stable_win64_console.exe --headless --path . --quit-after 1800 -- --m0-test
```
Вторая команда прогоняет `scripts/tests/test_m0.gd` (цикл фаз, сигналы, save/load,
F1/F2) и печатает `M0-TEST: ALL OK` либо `FAIL`-строки с ненулевым кодом возврата.

## Где что лежит
| Путь | Что |
|---|---|
| `docs/GAME_BRIEF.md` | Дизайн-бриф (источник истины по механикам) |
| `docs/TEAM.md` | Разделение работы между разработчиками A и B |
| `docs/CONTRACTS.md` | Стабильный API: сигналы EventBus, методы GameState, PhaseManager |
| `docs/DECISIONS.md` | Журнал решений по неоднозначностям |
| `AGENTS.md` | Правила работы (и для людей, и для агентов) |
| `autoload/` | Синглтоны: EventBus, GameState, PhaseManager, Economy*, HeatSystem*, NetSession*, SaveSystem |
| `data/balance.json` | Все числа баланса (длительности фаз, старт, house_cut, bet_cap) |
| `scripts/core/` | Balance (загрузчик JSON), QuokData, main.gd |
| `scenes/Main.tscn` | Корневая сцена (main scene проекта) |
| `scenes/ui/DebugPanel.tscn` | Отладочная панель (F2) |
| `scripts/tests/` | Headless-тесты |

\* Economy, HeatSystem, NetSession — заглушки с TODO до своих этапов (M4–M7).
