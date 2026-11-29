extends SceneTree
## Run: godot --headless --path . --script res://scripts/tests/test_b_foundation.gd

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS | ", label)
	else:
		failures += 1
		printerr("FAIL | ", label)

func _run() -> void:
	var state = root.get_node("GameState")
	var phases = root.get_node("PhaseManager")
	var bus = root.get_node("EventBus")
	var saves = root.get_node("SaveSystem")
	var quok_class = load("res://scripts/core/quok_data.gd")
	phases.start_new_game()
	var initial: int = state.get_coins()
	state.add_coins(-initial - 1)
	state.add_coins(0)
	state.add_coins(9223372036854775807)
	_check(state.get_coins() == initial, "negative, zero and overflow credit rejected")
	_check(not state.spend_coins(-1) and not state.spend_coins(initial + 1), "invalid debits rejected")
	state.add_ingredients("", 5)
	state.add_ingredients("meat", -1)
	_check(state.get_ingredients().is_empty(), "invalid stock rejected")
	state.add_fame(-5)
	_check(state.get_fame() == 0, "fame cannot be negative")
	state.set_heat(25.0)
	state.set_heat(NAN)
	state.set_hype(INF)
	_check(state.get_heat() == 25.0 and state.get_hype() == 0.0, "non-finite counters rejected")
	var q = quok_class.new()
	q.id = "q1"
	q.hp = 10
	q.hp_current = 10
	q.traits.append("brave")
	q.jobs["cook"] = 1
	var captured := [0]
	var removed := [0]
	bus.quok_captured.connect(func(copy: Resource) -> void:
		captured[0] += 1
		copy.hp = 99)
	bus.quok_removed.connect(func(_id: String) -> void: removed[0] += 1)
	state.add_quok(q)
	state.add_quok(q)
	state.add_quok(null)
	state.add_quok(quok_class.new())
	q.hp = 99
	q.traits.clear()
	q.jobs["cook"] = 3
	var view: Array = state.get_quoks()
	view[0].hp = -1
	view[0].traits.clear()
	view[0].jobs["cook"] = 3
	var actual: Array = state.get_quoks()
	_check(actual.size() == 1 and captured[0] == 1, "duplicate and invalid quoks rejected, event once")
	_check(actual[0].hp == 10 and actual[0].traits.size() == 1 and actual[0].jobs["cook"] == 1, "input, getter and event are independent copies")
	state.remove_quok("q1")
	_check(state.get_quoks().is_empty() and removed[0] == 1, "removal emits once")
	var starts: Array = []
	bus.day_started.connect(func(d: int) -> void: starts.append([d, state.get_current_phase()]))
	phases.go_to_phase(phases.Phase.REPORT)
	phases.next_phase()
	_check(starts == [[2, phases.Phase.PREP]], "day_started sees PREP of new day")
	state.set_phase(99)
	state.set_day(0)
	_check(state.get_day() == 2 and state.get_current_phase() == phases.Phase.PREP, "invalid day and phase rejected")
	var snapshot: Dictionary = state.to_dict()
	var path := "user://test_b_foundation_save.json"
	_check(saves.save_game(path), "save valid state")
	state.add_coins(7)
	_check(saves.save_game(path), "replace existing save")
	var saved: Dictionary = state.to_dict()
	state.add_coins(1)
	var loaded := [0]
	bus.state_loaded.connect(func() -> void: loaded[0] += 1)
	_check(saves.load_game(path) and state.to_dict() == saved and loaded[0] == 1, "restore valid save and notify")
	for invalid in [
		{}, {"day": 0}, {"phase": 99}, {"coins": -1}, {"coins": 1.5},
		{"ingredients": {"meat": -2}}, {"heat": "abc"},
		{"quoks": [{"id": "a", "hp": 0}]},
		{"quoks": [{"id": "a"}, {"id": "a"}]},
	]:
		var broken: Dictionary = snapshot.duplicate(true)
		if invalid.is_empty():
			broken = {}
		else:
			broken.merge(invalid, true)
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(broken))
		file.close()
		_check(not saves.load_game(path) and state.to_dict() == saved and loaded[0] == 1, "invalid save rejected atomically: " + str(invalid))
	state.from_dict({"day": 0})
	_check(state.to_dict() == saved, "invalid direct restore preserves live state")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("B-FOUNDATION: ", "ALL OK" if failures == 0 else "%d FAILED" % failures)
	quit(0 if failures == 0 else 1)
