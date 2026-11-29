# Задачи разработчика A — «Мир и действие»

Чек-лист этапов A по `docs/TEAM.md` §5. Статусы: `[x]` принято, `[~]` в работе,
`[ ]` todo. Чужие этапы (B) здесь не дублируются — см. `docs/tasks/B.md`.

## Мои папки (TEAM.md §2)

`scenes/player/`, `scenes/combat/`, `scenes/expedition/`, `scenes/net/`,
`scenes/dev/`, `scripts/core/player/`, `scripts/systems/capture/`,
`data/player/`, `data/enemies/`, `data/skills/`, свои тесты в `scripts/tests/`
(`test_a_*.gd`).

## Чужие папки (не трогать)

`scenes/venue/`, `scenes/guest/`, `scenes/raid/`, `scenes/quok/`, `scenes/ui/`
(кроме DebugPanel), `scripts/systems/` (кроме `capture/`), `data/quoks|traits|jobs|guests|recipes|upgrades/`.
Общее (`autoload/`, `project.godot`, `data/balance.json`, `scripts/core/*`,
DebugPanel) — только маленькими `[SHARED]`-коммитами.

## Мои контракты (я производитель или вызывающий)

- Эмиту: `EventBus.enemy_killed`, `EventBus.expedition_finished` (формат `result` —
  предложение в TEAM.md §3, согласовать с B).
- Вызываю: `GameState.add_ingredients()`, `GameState.add_quok()` (реализация B, есть с M0).
- Потребляю: `GameState.get_buffs()` (заглушка до M4), структуру `QuokData` (владелец B).

---

## M0. Скелет — принято `[x]`

Общий, закрыт. Ничего не делаем.

## M1. Игрок и движение — в работе `[~]`

| Задача | Критерии приёмки (бриф 12.M1) | Зависимости от B | Контракты |
|---|---|---|---|
| [ ] `CharacterBody3D` + камера от 3-го лица (`scenes/player/`, `scripts/core/player/`) | подкат и wall-jump работают | нет | не трогает (input map `move_*`, `jump`, `slide`, `dodge` заполнен в M0) |
| [ ] Бег с инерцией, прыжок | импульс сохраняется | нет | — |
| [ ] Подкат (slide), отскок от стены (wall-jump) | нет застреваний | нет | — |

## M2. Бой и вылазка — todo `[ ]`

| Задача | Критерии приёмки (бриф 12.M2) | Зависимости от B | Контракты |
|---|---|---|---|
| [ ] Hitbox/hurtbox, лёгкая/тяжёлая атака, уклон с i-кадрами (`scenes/combat/`) | вылазка проходится за 6–8 минут | нет | использует `attack_light/heavy`, `dodge` |
| [ ] 3 типа врагов + босс (`data/enemies/`) | — | нет | эмил `enemy_killed` (формат `loot` из CONTRACTS.md) |
| [ ] Генератор 4–6 комнат по seed (`scenes/expedition/`) | — | нет | — |
| [ ] Добыча: `add_ingredients`, финал: `expedition_finished` | добыча попадает в инвентарь (видна в DebugPanel) | нет — GameState готов с M0 | вызывает `GameState.add_ingredients`; эмил `expedition_finished` |
| [ ] Тест `scripts/tests/test_a_expedition.gd` (seed → состав комнат детерминирован) | — | — | — |

## M3 (часть A). Поимка квоков — todo `[ ]`

| Задача | Критерии приёмки (бриф 12.M3, часть A) | Зависимости от B | Контракты |
|---|---|---|---|
| [ ] Поимка: HP врага < порога → клетка → таймер → успех по редкости (бриф 11.4), код в `scripts/systems/capture/` + сцены в `scenes/expedition/` | пойманный квок уходит в инвентарь (`GameState.quoks`) и сохраняется | QuokData-поля (есть с M0); экран распределения B — **не ждём**, проверяем DebugPanel + save/load | заполняем `QuokData`, вызывает `GameState.add_quok` (эмитит `quok_captured` для B) |

## Сетевая заготовка (после M6, до M7) — todo `[ ]`

| Задача | Критерии | Зависимости от B | Контракты |
|---|---|---|---|
| [ ] Лобби + ENet-хост + `MultiplayerSpawner` (`scenes/net/`) | два клиента видят друг друга и спавн | нет (своя половина M7) | `NetSession` (общий стаб) — только читаем/вызываем как объявлен |
| [ ] Синхронизация персонажа (`MultiplayerSynchronizer`) | позиции корректны у 2 клиентов | нет | — |

## M7 (часть A). Кооп: игрок и бой — todo `[ ]`

Идёт **строго первым**, перед частью B (TEAM.md §5).

| Задача | Критерии приёмки (бриф 12.M7, часть A) | Зависимости от B | Контракты |
|---|---|---|---|
| [ ] Лобби, подключение 2–4 игроков | 2–4 игрока проходят день | нет | — |
| [ ] Синхронизация боя и добычи (только хост начисляет) | drop-in/drop-out не ломает состояние | после A-части B делает экономику через RPC | вызывает GameState-методы только на хосте |

## M9. Дерево классов — todo `[ ]`

| Задача | Критерии приёмки (бриф 12.M9) | Зависимости от B | Контракты |
|---|---|---|---|
| [ ] 2 класса по 6–8 узлов (`data/player/`); экран дерева — своя сцена в `scenes/player/` (в `scenes/ui/`, принадлежащий B, не пишем) | узлы реально меняют цифры | баффы кухни приходят через `GameState.get_buffs()` (B, M4) | потребитель `get_buffs()`; новые методы GameState — только через DECISIONS.md |

## M11 (часть A). Полировка — todo `[ ]`

- [ ] VFX/звук боя, движения и вылазки; game-feel (тряска камеры, hit-stop — из Optional не берём).
- [ ] Приёмка: совместный прогон с B, претензий по своей половине нет.

---

Мой вклад в покрытие M0–M11: M0, M1, M2, M3(A), M7(A), M9, M11(A).
Остальные этапы — `docs/tasks/B.md`.
