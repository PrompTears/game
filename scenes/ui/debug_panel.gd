extends CanvasLayer
## DebugPanel (M0): состояние GameState + кнопки отладки цикла (бриф 12, M0).
## F2 (debug_toggle_panel) скрывает/показывает панель.
## Панель для простоты читает GameState каждый кадр — допустимо для ОТЛАДКИ;
## игровой UI обязан подписываться на EventBus (docs/CONTRACTS.md). DECISIONS.md.
## Чтение состояния — через геттеры GameState (AGENTS.md).

# Константы отладочных кнопок (не баланс — AGENTS.md, п. «числа только в data/»).
const DEBUG_COINS := 100
const DEBUG_HEAT_STEP := 10.0
const DEBUG_QUOK_COUNT := 3

func _ready() -> void:
	$Panel/VBox/BtnNextPhase.pressed.connect(PhaseManager.next_phase)
	$Panel/VBox/BtnCoins.pressed.connect(_on_coins_pressed)
	$Panel/VBox/BtnHeat.pressed.connect(_on_heat_pressed)
	$Panel/VBox/BtnLoot.pressed.connect(_on_grant_loot_pressed)
	$Panel/VBox/BtnSave.pressed.connect(func() -> void: SaveSystem.save_game())
	$Panel/VBox/BtnLoad.pressed.connect(func() -> void: SaveSystem.load_game())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_toggle_panel"):
		$Panel.visible = not $Panel.visible
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if $Panel.visible:
		$Panel/VBox/StateLabel.text = _state_text()

func _on_coins_pressed() -> void:
	GameState.add_coins(DEBUG_COINS)

func _on_heat_pressed() -> void:
	GameState.set_heat(GameState.get_heat() + DEBUG_HEAT_STEP)

## «Выдать тестовую добычу и 3 квоков»: 5 единиц ингредиентов и 3 тестовых
## QuokData — только через методы GameState. Числа — тестовые, не баланс.
func _on_grant_loot_pressed() -> void:
	GameState.add_ingredients("meat", 3)
	GameState.add_ingredients("herbs", 2)
	for i in DEBUG_QUOK_COUNT:
		var quok := QuokData.new()
		quok.id = "test_quok_%d_%d" % [Time.get_ticks_msec(), i]
		quok.name = "Тест-квок %d" % (i + 1)
		quok.species = "test"
		quok.rarity = 1
		quok.hp = 10
		quok.atk = 3
		quok.def = 2
		quok.speed = 4
		quok.hp_current = quok.hp
		GameState.add_quok(quok)

func _state_text() -> String:
	var phase: int = GameState.get_current_phase()
	var lines := [
		"День %d — фаза %s (%.0f с)" % [
			GameState.get_day(),
			PhaseManager.get_phase_name(phase),
			PhaseManager.get_phase_duration(phase),
		],
		"Монеты: %d" % GameState.get_coins(),
		"Ингредиенты: %s" % _ingredients_text(),
		"Слава: %d" % GameState.get_fame(),
		"Hype: %.0f / 100" % GameState.get_hype(),
		"Heat: %.0f / 100" % GameState.get_heat(),
		"Квоки: %d" % GameState.get_quoks().size(),
		"Баффы: %d (заглушка)" % GameState.get_buffs().size(),
	]
	return "\n".join(lines)

func _ingredients_text() -> String:
	var ing := GameState.get_ingredients()
	if ing.is_empty():
		return "—"
	var parts: Array[String] = []
	for id in ing:
		parts.append("%s: %d" % [id, int(ing[id])])
	return ", ".join(parts)
