class_name TestM0
extends Node
## M0 headless-проверка (критерии приёмки 2–5). Запуск:
##   Godot_v4.7.1-stable_win64_console.exe --headless --path . --quit-after 1800 -- --m0-test
## Main подхватывает флаг --m0-test, добавляет этот узел, прогоняет проверки,
## печатает PASS/FAIL и завершает процесс: код 0 — всё в порядке, 1 — есть падения.

signal run_finished(code: int)

# physical_keycode клавиш (совпадают с project.godot).
const KEYCODE_F1 := 4194332
const KEYCODE_F2 := 4194333

var _failures := 0

func _ready() -> void:
	get_tree().process_frame.connect(_run, CONNECT_ONE_SHOT)

func _run() -> void:
	# 1) Автолоады на месте.
	for singleton_name in ["EventBus", "GameState", "PhaseManager", "Economy", "HeatSystem", "NetSession", "SaveSystem"]:
		_check(get_tree().root.get_node_or_null("/root/" + singleton_name) != null, "Автолоад: " + singleton_name)

	# 2) Старт новой игры (числа — из data/balance.json).
	PhaseManager.start_new_game()
	_check(GameState.get_day() == 1, "Старт: день 1")
	_check(GameState.get_current_phase() == PhaseManager.Phase.PREP, "Старт: фаза PREP")
	_check(GameState.get_coins() == 100, "Старт: 100 монет из balance.json")
	_check(is_zero_approx(GameState.get_hype()) and is_zero_approx(GameState.get_heat()), "Старт: Hype/Heat нули")
	_check(GameState.get_buffs().is_empty(), "get_buffs() — заглушка M0")

	# 3) Полный круг фаз + сигналы цикла.
	var counters := {"phase": 0, "day_started": 0, "day_ended": 0}
	EventBus.phase_changed.connect(func(_old: int, _new: int) -> void: counters["phase"] += 1)
	EventBus.day_started.connect(func(_day: int) -> void: counters["day_started"] += 1)
	EventBus.day_ended.connect(func(_day: int) -> void: counters["day_ended"] += 1)
	var phase_sequence: Array = []
	for _i in 7:
		PhaseManager.next_phase()
		phase_sequence.append(GameState.get_current_phase())
	var expected_sequence := [
		PhaseManager.Phase.EXPEDITION,
		PhaseManager.Phase.ALLOCATE,
		PhaseManager.Phase.TAVERN,
		PhaseManager.Phase.PIT,
		PhaseManager.Phase.REPORT,
		PhaseManager.Phase.PREP,
		PhaseManager.Phase.EXPEDITION,
	]
	_check(phase_sequence == expected_sequence, "Круг PREP→…→REPORT→(день+1)→PREP→EXPEDITION")
	_check(counters["phase"] == 7, "phase_changed на каждом из 7 переходов")
	_check(counters["day_ended"] == 1 and counters["day_started"] == 1, "day_ended/day_started по одному на смену дня")
	_check(GameState.get_day() == 2, "День вырос до 2")

	# 4) Ресурсы и клэмпы.
	_check(not GameState.spend_coins(100000), "spend_coins отказывает при нехватке")
	_check(GameState.spend_coins(50), "spend_coins(50) успешен")
	GameState.add_coins(25)
	_check(GameState.get_coins() == 75, "Монеты: 100-50+25=75")
	GameState.add_ingredients("test_meat", 4)
	_check(int(GameState.get_ingredients().get("test_meat", 0)) == 4, "add_ingredients")
	_check(not GameState.spend_ingredients("test_meat", 10), "spend_ingredients отказывает при нехватке")
	_check(GameState.spend_ingredients("test_meat", 4), "spend_ingredients(4) успешен")
	_check(not GameState.get_ingredients().has("test_meat"), "Запись ингредиента удалена при обнулении")
	GameState.set_heat(150.0)
	_check(GameState.get_heat() == 100.0, "Heat зажат верхним краем 100")
	GameState.set_hype(-5.0)
	_check(GameState.get_hype() == 0.0, "Hype зажат нулём")

	# 5) Квоки.
	var captured_events := [0]
	EventBus.quok_captured.connect(func(_quok: Resource) -> void: captured_events[0] += 1)
	var quok := QuokData.new()
	quok.id = "test_quok_1"
	quok.name = "Тест-квок"
	quok.hp = 10
	GameState.add_quok(quok)
	_check(GameState.get_quoks().size() == 1, "add_quok добавил квока")
	_check(captured_events[0] == 1, "add_quok эмитил quok_captured")
	GameState.remove_quok("test_quok_1")
	_check(GameState.get_quoks().is_empty(), "remove_quok удалил квока")
	GameState.add_quok(quok)

	# 6) Save/load: сохранить -> изменить -> загрузить -> сравнить.
	var save_path := "user://m0_selftest.json"
	GameState.add_coins(7)
	GameState.add_ingredients("test_herb", 3)
	GameState.set_heat(42.0)
	PhaseManager.go_to_phase(PhaseManager.Phase.PIT)
	_check(SaveSystem.save_game(save_path), "save_game → user://m0_selftest.json")
	GameState.spend_coins(80)
	GameState.set_heat(1.0)
	PhaseManager.start_new_game()
	_check(SaveSystem.load_game(save_path), "load_game")
	_check(GameState.get_coins() == 82, "Монеты восстановлены")
	_check(int(GameState.get_ingredients().get("test_herb", 0)) == 3, "Ингредиенты восстановлены")
	_check(GameState.get_heat() == 42.0, "Heat восстановлен")
	_check(GameState.get_current_phase() == PhaseManager.Phase.PIT, "Фаза восстановлена")
	_check(GameState.get_day() == 2, "День восстановлен")
	var loaded_quoks := GameState.get_quoks()
	_check(loaded_quoks.size() == 1 and loaded_quoks[0].name == "Тест-квок", "Квок восстановлен")

	# 7) Числа читаются из balance.json, а не из кода.
	_check(PhaseManager.get_phase_duration(PhaseManager.Phase.EXPEDITION) == 420.0, "Длительность EXPEDITION=420 с")
	_check(PhaseManager.get_phase_name(PhaseManager.Phase.ALLOCATE) == "ALLOCATE", "get_phase_name")
	_check(is_equal_approx(Balance.house_cut(), 0.1), "house_cut=0.10")
	_check(Balance.bet_cap() == 500, "bet_cap=500")

	# 8) DebugPanel и горячие клавиши (симуляция ввода).
	var panel := get_tree().root.get_node_or_null("Main/DebugPanel") as CanvasLayer
	_check(panel != null, "DebugPanel подключён к Main")
	if panel != null:
		var panel_control := panel.get_node_or_null("Panel") as Control
		_check(panel_control != null, "У панели есть Panel")
		_check(panel_control != null and panel_control.visible, "Панель видна на запуске (приёмка 2)")
		var phase_before := GameState.get_current_phase()
		_send_key(KEYCODE_F1)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(GameState.get_current_phase() != phase_before, "F1 (debug_next_phase) меняет фазу (приёмка 3)")
		_send_key(KEYCODE_F2)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(panel_control != null and not panel_control.visible, "F2 скрыла панель (приёмка 2)")
		_send_key(KEYCODE_F2)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(panel_control != null and panel_control.visible, "F2 снова показала панель (приёмка 2)")

	# Итог.
	if _failures == 0:
		print("M0-TEST: ALL OK")
	else:
		print("M0-TEST: FAILURES = %d" % _failures)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	run_finished.emit(0 if _failures == 0 else 1)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS | %s" % label)
	else:
		_failures += 1
		printerr("FAIL | %s" % label)

func _send_key(physical_keycode: int) -> void:
	var pressed := InputEventKey.new()
	pressed.physical_keycode = physical_keycode
	pressed.pressed = true
	Input.parse_input_event(pressed)
	var released := InputEventKey.new()
	released.physical_keycode = physical_keycode
	released.pressed = false
	Input.parse_input_event(released)
