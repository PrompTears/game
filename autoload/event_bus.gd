extends Node
## EventBus — глобальные сигналы игры (бриф 11.2).
## Только сигналы, логики нет. Стабильный API: см. docs/CONTRACTS.md.
## Любая система сообщает о событиях через эти сигналы; менять — только с записью
## в docs/DECISIONS.md.

## Смена фазы дня. Значения — PhaseManager.Phase.
signal phase_changed(old_phase: int, new_phase: int)

## Наступил новый день (после фазы REPORT или при старте игры).
signal day_started(day: int)

## День завершён (переход из REPORT).
signal day_ended(day: int)

## Враг убит в вылазке. loot: ingredient_id -> количество. (Этап M2.)
signal enemy_killed(enemy_id: String, loot: Dictionary)

## Квок добавлен в пул заведения (поимка или выдача).
signal quok_captured(quok_data: Resource)

## Вылазка завершена, передан результат. (Этап M2.)
signal expedition_finished(result: Dictionary)

## Изменились ресурсы: монеты, ингредиенты или слава.
signal resources_changed()

## Внимание власти изменилось, 0..100.
signal heat_changed(value: float)

## Накал зала изменился, 0..100.
signal hype_changed(value: float)

## Квок удалён из пула заведения.
signal quok_removed(id: String)

## Полный снимок успешно загружен из сохранения.
signal state_loaded()
