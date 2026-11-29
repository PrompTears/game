class_name TavernService
extends RefCounted
## Local shift state. Economy is owned by GameState, never duplicated here.
signal changed
signal guest_departed(seat: int, guest_id: int)
signal dish_thrown(seat: int, item_id: int)
signal shift_reset
signal furniture_changed
signal queue_departed(guest_id: int)

const CONFIG_PATH := "res://data/recipes/tavern_basic.json"
var _rules: Dictionary
var _state: Node
var _tables: Array[float] = [] # -1 = empty; otherwise seconds of patience
var _arrival_left := 0.0
var _queue: Array[int] = []
var _escort := -1
var _next_id := 0
var _occupants: Array[int] = []
var _pour_left := 0.0
var _irritation: Dictionary = {}
var _queue_wait: Dictionary = {}
var _strength: Dictionary = {}
var _broken_chairs: Dictionary = {}
var _broken_tables: Dictionary = {}
var _drinking: Array[bool] = []
const ITEMS = preload("res://scripts/systems/tavern_items.gd")
var items := ITEMS.new()
var _running := false
var _served := 0
var _lost := 0

func _init(state: Node, table_count: int) -> void:
	_state = state
	_rules = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	_occupants.resize(table_count)
	_occupants.fill(-1)
	_drinking.resize(table_count)
	_drinking.fill(false)
	_tables.resize(table_count)
	_tables.fill(-1.0)

func start() -> void:
	_irritation.clear()
	_queue_wait.clear()
	_strength.clear()
	_broken_chairs.clear()
	_broken_tables.clear()
	_drinking.fill(false)
	_tables.fill(-1.0)
	_queue.clear()
	_occupants.fill(-1)
	_escort = -1
	_next_id = 0
	for i in mini(int(_rules.initial_guests), int(_rules.queue_capacity)):
		_enqueue()
	_arrival_left = float(_rules.arrival_seconds)
	_pour_left = 0.0
	items.reset(int(_rules.mug_count))
	_served = 0
	_lost = 0
	_running = true
	shift_reset.emit()
	advance(0.0)

func stop() -> void:
	_irritation.clear()
	_queue_wait.clear()
	_strength.clear()
	_broken_chairs.clear()
	_broken_tables.clear()
	_drinking.fill(false)
	_running = false
	_queue.clear()
	_escort = -1
	_occupants.fill(-1)
	_tables.fill(-1.0)
	_pour_left = 0.0
	items.reset(0)
	shift_reset.emit()
	changed.emit()

func is_running() -> bool:
	return _running

func rules() -> Dictionary:
	return _rules.duplicate(true)

func view() -> Dictionary:
	return {"tables": _tables.duplicate(), "queue": _queue.duplicate(), "escort": _escort, "occupants": _occupants.duplicate(), "pour_left": _pour_left,
		"irritation": _irritation.duplicate(), "queue_wait": _queue_wait.duplicate(), "strength": _strength.duplicate(), "broken_chairs": _broken_chairs.duplicate(), "broken_tables": _broken_tables.duplicate(), "drinking": _drinking.duplicate(), "items": items.snapshot(), "hand": items.hand(), "served": _served, "lost": _lost,
		"running": _running}

func _enqueue() -> void:
	if _queue.size() < int(_rules.queue_capacity):
		_queue.append(_next_id)
		_queue_wait[_next_id] = 0.0
		_strength[_next_id] = _next_id % 2 == 1
		_next_id += 1

func can_pick_guest() -> bool:
	return _running and _escort < 0 and items.hand() < 0 and not _queue.is_empty() and _has_free_seat()

func pick_guest() -> bool:
	if not can_pick_guest():
		return false
	_escort = _queue.pop_front()
	changed.emit()
	return true

func can_seat_guest(seat: int) -> bool:
	return _running and _escort >= 0 and seat >= 0 and seat < _tables.size() and not seat_broken(seat) and _tables[seat] == -1.0 and items.at("seat:%d" % seat) < 0

func seat_guest(seat: int) -> bool:
	if not can_seat_guest(seat):
		return false
	_occupants[seat] = _escort
	_irritation[_escort] = 0.0
	_queue_wait.erase(_escort)
	_escort = -1
	_tables[seat] = float(_rules.patience_seconds)
	changed.emit()
	return true

func _has_free_seat() -> bool:
	for i in _tables.size():
		if _tables[i] < 0.0 and not seat_broken(i) and items.at("seat:%d" % i) < 0:
			return true
	return false

func seat_broken(seat: int) -> bool:
	return _broken_chairs.has(seat) or _broken_tables.has(seat / 2)

func can_repair(seat: int) -> bool:
	return _running and seat >= 0 and seat < _tables.size() and seat_broken(seat) and _escort < 0 and items.hand() < 0 and _tables[seat] < 0 and items.at("seat:%d" % seat) < 0

func repair(seat: int) -> bool:
	if not can_repair(seat):
		return false
	_broken_chairs.erase(seat)
	_broken_tables.erase(seat / 2)
	furniture_changed.emit()
	changed.emit()
	return true

func _hand_content() -> String:
	return str(items.item(items.hand()).get("content", ""))

func can_rack_action() -> bool:
	if not _running or _escort >= 0:
		return false
	var id := items.hand()
	return items.at("rack") >= 0 if id < 0 else items.item(id).kind == "mug" and _hand_content() in ["empty", "dirty"]

func rack_action() -> bool:
	if not can_rack_action():
		return false
	var id := items.hand()
	if id >= 0:
		if items.item(id).kind != "mug" or _hand_content() not in ["empty", "dirty"]:
			return false
		items.set_content(id, "empty")
		items.place("rack")
	else:
		if not items.pickup(items.at("rack")):
			return false
	changed.emit()
	return true

func can_barrel_action() -> bool:
	if not _running or _escort >= 0 or _pour_left > 0.0:
		return false
	if items.at("barrel") >= 0:
		return items.hand() < 0
	return items.hand() >= 0 and items.item(items.hand()).kind == "mug" and _hand_content() == "empty" and _state.get_coins() >= int(_rules.supply_price)

func barrel_action() -> bool:
	if not can_barrel_action():
		return false
	var id := items.at("barrel")
	if id >= 0:
		if not items.pickup(id):
			return false
	else:
		if items.hand() < 0 or items.item(items.hand()).kind != "mug" or _hand_content() != "empty":
			return false
		if not _state.spend_coins(int(_rules.supply_price)):
			return false
		items.place("barrel")
		_pour_left = float(_rules.pour_seconds)
	changed.emit()
	return true

func can_counter_action(slot: int) -> bool:
	if not _running or _escort >= 0 or slot < 0 or slot >= int(_rules.counter_slots):
		return false
	return (items.at("counter:%d" % slot) >= 0) != (items.hand() >= 0)

func counter_action(slot: int) -> bool:
	if not can_counter_action(slot):
		return false
	var location := "counter:%d" % slot
	var id := items.at(location)
	var ok := items.pickup(id) if id >= 0 else items.place(location)
	if ok:
		changed.emit()
	return ok

func drop() -> bool:
	if not _running or not items.place("floor"):
		return false
	changed.emit()
	return true

func pick_dropped(id: int) -> bool:
	if not _running or _escort >= 0 or items.item(id).get("location", "") != "floor":
		return false
	if not items.pickup(id):
		return false
	changed.emit()
	return true

func can_seat_action(seat: int) -> bool:
	if not _running or seat < 0 or seat >= _tables.size() or _drinking[seat]:
		return false
	if _escort >= 0:
		return can_seat_guest(seat)
	var id := items.at("seat:%d" % seat)
	if id >= 0:
		return items.hand() < 0 and _tables[seat] < 0
	return can_repair(seat) or (_tables[seat] > 0 and _hand_content() == "beer" and items.item(items.hand()).kind == "mug")

func seat_action(seat: int) -> bool:
	if not can_seat_action(seat):
		return false
	if _escort >= 0:
		return seat_guest(seat)
	var location := "seat:%d" % seat
	var id := items.at(location)
	if id >= 0:
		if not items.pickup(id):
			return false
		changed.emit()
		return true
	if can_repair(seat):
		return repair(seat)
	items.place(location)
	_drinking[seat] = true
	_tables[seat] = float(_rules.drink_seconds)
	_served += 1
	_state.add_coins(int(_rules.beer_price))
	_state.set_hype(_state.get_hype() + float(_rules.hype_served))
	changed.emit()
	return true

func _finish_guest(seat: int) -> void:
	var guest_id := _occupants[seat]
	var anger := float(_irritation.get(guest_id, 0.0))
	var drinking := _drinking[seat]
	var strong := bool(_strength.get(guest_id, false))
	_tables[seat] = -1.0
	_occupants[seat] = -1
	_drinking[seat] = false
	_irritation.erase(guest_id)
	_strength.erase(guest_id)
	if drinking:
		var location := "seat:%d" % seat
		var id := items.at(location)
		items.set_content(id, "dirty")
		if anger + 0.000000001 >= float(_rules.throw_threshold) and items.move_world(id, location, "floor"):
			dish_thrown.emit(seat, id)
	else:
		if strong:
			_broken_tables[seat / 2] = true
		else:
			_broken_chairs[seat] = true
		furniture_changed.emit()
		_lost += 1
		_state.set_hype(_state.get_hype() - float(_rules.hype_lost))
	guest_departed.emit(seat, guest_id)

func _grow_irritation(id: int, step: float) -> void:
	_irritation[id] = minf(1.0, float(_irritation[id]) + step / float(_rules.patience_seconds))

## Advance to successive event boundaries; behavior is independent of frame size.
func advance(seconds: float) -> void:
	if not _running or not is_finite(seconds) or seconds < 0.0 or seconds > 3600.0:
		return
	var remaining := seconds
	while true:
		for i in _tables.size():
			if _tables[i] >= 0.0 and _tables[i] <= 0.0:
				_finish_guest(i)
		for id in _queue.duplicate():
			if float(_queue_wait[id]) >= 1.0:
				_queue.erase(id)
				_queue_wait.erase(id)
				_strength.erase(id)
				_lost += 1
				queue_departed.emit(id)
				_state.set_hype(_state.get_hype() - float(_rules.hype_lost))
		if _arrival_left <= 0.0:
			_enqueue()
			_arrival_left = float(_rules.arrival_seconds)
		if remaining <= 0.0:
			break
		var step := minf(remaining, _arrival_left)
		if _pour_left > 0.0:
			step = minf(step, _pour_left)
		for id in _queue:
			step = minf(step, maxf(0.000000001, (1.0 - float(_queue_wait[id])) * float(_rules.queue_seconds)))
		for patience in _tables:
			if patience > 0.0:
				step = minf(step, patience)
		if _pour_left > 0.0:
			_pour_left = maxf(0.0, _pour_left - step)
			if _pour_left == 0.0:
				items.set_content(items.at("barrel"), "beer")
		for id in _queue:
			_queue_wait[id] = minf(1.0, float(_queue_wait[id]) + step / float(_rules.queue_seconds))
		for i in _tables.size():
			if _tables[i] > 0.0:
				if not _drinking[i]:
					_grow_irritation(_occupants[i], step)
				_tables[i] = maxf(0.0, _tables[i] - step)
		_arrival_left = maxf(0.0, _arrival_left - step)
		remaining = maxf(0.0, remaining - step)
	changed.emit()
