extends Node
## Main — корневая сцена M0: точка входа. Запускает игровой цикл и отладку.
## Игрового контента в M0 нет (бриф 12: только скелет).

func _ready() -> void:
	PhaseManager.start_new_game()
	_maybe_start_selftest()

## Отладочная горячая клавиша debug_next_phase (F1) — следующий переход фаз.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_next_phase"):
		PhaseManager.next_phase()

## Headless-проверка M0: запуск с `-- --m0-test` (команда в README).
func _maybe_start_selftest() -> void:
	if not OS.get_cmdline_user_args().has("--m0-test"):
		return
	var tester := TestM0.new()
	add_child(tester)
	tester.run_finished.connect(func(code: int) -> void: get_tree().quit(code))
