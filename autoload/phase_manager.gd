extends Node
## PhaseManager — конечный автомат фаз дня (бриф 6.1, 11.2).
## PREP -> EXPEDITION -> ALLOCATE -> TAVERN -> PIT -> REPORT -> (день+1) -> PREP.
## Фаза вылазки называется EXPEDITION: слово «RAID/облава» зарезервировано
## за рейдом власти (бриф, примечание к 11.2; DECISIONS.md).
## Длительности фаз берутся из data/balance.json через Balance (таймеры — позже).

enum Phase { PREP, EXPEDITION, ALLOCATE, TAVERN, PIT, REPORT }

## Полный сброс и начало игры: день 1, фаза PREP, стартовые значения из balance.json.
## Эмитит day_started(1); phase_changed при старте не эмитится (DECISIONS.md).
func start_new_game() -> void:
	GameState.from_dict(Balance.new_game_state_dict())
	EventBus.day_started.emit(GameState.get_day())

## Переход к следующей фазе. После REPORT — конец дня, день+1, возврат в PREP.
func next_phase() -> void:
	var current: int = GameState.get_current_phase()
	if current < Phase.PREP or current > Phase.REPORT:
		push_error("PhaseManager: неизвестная фаза %d" % current)
		return
	if current == Phase.REPORT:
		var finished_day := GameState.get_day()
		EventBus.day_ended.emit(finished_day)
		GameState.set_day(finished_day + 1)
		GameState.set_phase(Phase.PREP)
		EventBus.day_started.emit(GameState.get_day())
	else:
		GameState.set_phase(current + 1)

## Принудительный переход в произвольную фазу (отладка, будущие события).
func go_to_phase(p: int) -> void:
	if p < Phase.PREP or p > Phase.REPORT:
		push_error("PhaseManager: неизвестная фаза %d" % p)
		return
	GameState.set_phase(p)

## Читаемое имя фазы, например "EXPEDITION".
func get_phase_name(p: int) -> String:
	if p < Phase.PREP or p > Phase.REPORT:
		return "UNKNOWN"
	return Phase.keys()[p]

## Длительность фазы в секундах из data/balance.json. В M0 только как значение,
## таймеров фаз пока нет (TODO(M2+): таймер фазы и авто-переход).
func get_phase_duration(p: int) -> float:
	return Balance.phase_duration(get_phase_name(p))
