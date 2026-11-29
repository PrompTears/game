class_name TavernService
extends RefCounted
## Local shift state. Economy is owned by GameState, never duplicated here.
signal changed
signal guest_departed(seat: int, guest_id: int)
signal dish_thrown(seat: int, item_id: int)
signal shift_reset
signal tip_awarded(seat: int, percent: int)
signal payment_spawned(id: int, seat: int, amount: int)
signal furniture_changed
signal queue_departed(guest_id: int)

const CONFIG_PATH := "res://data/recipes/tavern_basic.json"
var _rules: Dictionary
var _state: Node
var _tables: Array[float] = [] # -1 = empty; otherwise seconds of patience
var _arrival_left := 0.0
var _queue: Array[int] = []
var _escort := -1
var _walking: Dictionary = {} # seat -> guest id, reserved until arrival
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
var upgrades := {"table": 0, "rack": 0, "barrel": 0, "decor": 0}
var payments: Dictionary = {}
var _payment_id := 0
var _rich: Dictionary = {}
var _rich_next: Dictionary = {}
var _rich_budget: Dictionary = {}
var _drink_duration: Dictionary = {}
var _repair_seat := -1
var _repair_elapsed := 0.0
var _second_pour := 0.0
var _shift_left := 0.0
var _closing := false
var progression := false

func reset_furniture() -> void:
	_broken_chairs.clear()
	_broken_tables.clear()
	furniture_changed.emit()

func prepare() -> void:
	stop()
	_state.set_hype(float(upgrades.decor) * float(_rules.decor_hype))

func buy_upgrade(kind: String) -> bool:
	if _running or not upgrades.has(kind) or upgrades[kind] >= 1:
		return false
	var price := int(_rules.upgrade_prices[kind])
	if _state.get_coins() < price + int(_rules.supply_price) or not _state.spend_coins(price):
		return false
	upgrades[kind] += 1
	if kind == "decor":
		_state.set_hype(float(upgrades.decor) * float(_rules.decor_hype))
	changed.emit()
	return true

func collect_payment(id: int) -> bool:
	if not payments.has(id):
		return false
	var amount: int = payments[id]
	payments.erase(id)
	_state.add_coins(amount)
	changed.emit()
	return true

func seat_unlocked(seat: int) -> bool:
	return not progression or seat < 4 or upgrades.table > 0

func request_close() -> void:
	if _running:
		_closing = true
		if _escort >= 0:
			_queue_wait.erase(_escort)
			_strength.erase(_escort)
			_rich.erase(_escort)
			_escort = -1
		for id in _queue:
			_queue_wait.erase(id)
			_strength.erase(id)
			_rich.erase(id)
		_queue.clear()
		changed.emit()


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
	if progression and _running:
		return
	_rich.clear()
	_rich_next.clear()
	_rich_budget.clear()
	_drink_duration.clear()
	cancel_repair()
	_second_pour = 0.0
	_closing = false
	_shift_left = float(_rules.shift_seconds)
	if progression:
		_state.set_hype(float(upgrades.decor) * float(_rules.decor_hype))
	_irritation.clear()
	_queue_wait.clear()
	_strength.clear()
	if not progression:
		_broken_chairs.clear()
		_broken_tables.clear()
	_drinking.fill(false)
	_tables.fill(-1.0)
	_queue.clear()
	_occupants.fill(-1)
	_escort = -1
	_walking.clear()
	_next_id = 0
	for i in mini(int(_rules.initial_guests), int(_rules.queue_capacity)):
		_enqueue()
	_arrival_left = float(_rules.arrival_seconds)
	_pour_left = 0.0
	items.reset(int(_rules.mug_count))
	if upgrades.rack > 0:
		for i in int(_rules.mug_count):
			items.create("mug", "empty", "rack2")
	_served = 0
	_lost = 0
	_running = true
	shift_reset.emit()
	advance(0.0)

func stop() -> void:
	_rich.clear()
	_rich_next.clear()
	_rich_budget.clear()
	_drink_duration.clear()
	cancel_repair()
	_second_pour = 0.0
	_irritation.clear()
	_queue_wait.clear()
	_strength.clear()
	if not progression:
		_broken_chairs.clear()
		_broken_tables.clear()
	_drinking.fill(false)
	_running = false
	_queue.clear()
	_escort = -1
	_walking.clear()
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
	return {"tables": _tables.duplicate(), "queue": _queue.duplicate(), "escort": _escort, "walking": _walking.duplicate(), "occupants": _occupants.duplicate(), "pour_left": _pour_left,
		"irritation": _irritation.duplicate(), "queue_wait": _queue_wait.duplicate(), "strength": _strength.duplicate(), "broken_chairs": _broken_chairs.duplicate(), "broken_tables": _broken_tables.duplicate(), "drinking": _drinking.duplicate(), "items": items.snapshot(), "hand": items.hand(), "served": _served, "lost": _lost,
		"drink_duration": _drink_duration.duplicate(), "rich_next": _rich_next.duplicate(), "running": _running, "rich": _rich.duplicate(), "second_pour": _second_pour, "closing": _closing, "shift_left": _shift_left}

func _enqueue() -> void:
	if _queue.size() < int(_rules.queue_capacity):
		_queue.append(_next_id)
		_queue_wait[_next_id] = 0.0
		_rich[_next_id] = progression and _state.get_hype() >= float(_rules.rich_hype) and _next_id % 3 == 0
		_strength[_next_id] = _next_id % 2 == 1 and not _rich[_next_id]
		_next_id += 1

func can_pick_guest() -> bool:
	return _running and not _closing and _escort < 0 and items.hand() < 0 and not _queue.is_empty() and _has_free_seat()

func pick_guest() -> bool:
	if not can_pick_guest():
		return false
	_escort = _queue.pop_front()
	changed.emit()
	return true

func can_seat_guest(seat: int) -> bool:
	return _running and _escort >= 0 and seat >= 0 and seat < _tables.size() and seat_available(seat) and _tables[seat] == -1.0 and items.at("seat:%d" % seat) < 0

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

func seat_available(seat: int) -> bool:
	return seat >= 0 and seat < _tables.size() and seat_unlocked(seat) and not seat_broken(seat) and not _walking.has(seat) and _tables[seat] < 0.0 and items.at("seat:%d" % seat) < 0

## Reserve directly at the reception. Order clock starts only upon arrival.
func dispatch_guest(seat: int, expected_id: int) -> bool:
	if not can_pick_guest() or _queue[0] != expected_id or not seat_available(seat):
		return false
	_walking[seat] = _queue.pop_front()
	_queue_wait.erase(expected_id)
	changed.emit()
	return true

func arrive_guest(seat: int, id: int) -> bool:
	if not _running or _walking.get(seat, -1) != id:
		return false
	_walking.erase(seat)
	if not seat_available(seat):
		_strength.erase(id)
		_rich.erase(id)
		_lost += 1
		_state.set_hype(_state.get_hype() - float(_rules.hype_lost))
		changed.emit()
		return false
	_occupants[seat] = id
	_irritation[id] = 0.0
	_tables[seat] = float(_rules.patience_seconds)
	changed.emit()
	return true

func _has_free_seat() -> bool:
	for i in _tables.size():
		if seat_available(i):
			return true
	return false

func seat_broken(seat: int) -> bool:
	return _broken_chairs.has(seat) or _broken_tables.has(seat / 2)

func can_repair(seat: int) -> bool:
	return (_running or progression) and seat >= 0 and seat < _tables.size() and seat_broken(seat) and not _walking.has(seat) and _escort < 0 and items.hand() < 0 and _tables[seat] < 0 and items.at("seat:%d" % seat) < 0

func cancel_repair() -> void:
	_repair_seat = -1
	_repair_elapsed = 0.0

func repair_progress(seat: int) -> float:
	return _repair_elapsed / float(_rules.repair_seconds) if seat == _repair_seat else 0.0

func hold_repair(seat: int, seconds: float) -> bool:
	if not can_repair(seat) or not is_finite(seconds) or seconds < 0.0:
		cancel_repair()
		return false
	if _repair_seat != seat:
		cancel_repair()
		_repair_seat = seat
	_repair_elapsed += seconds
	if _repair_elapsed + 0.000000001 < float(_rules.repair_seconds):
		return false
	cancel_repair()
	return repair(seat)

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

func can_rack_action(slot: int = 0) -> bool:
	if slot < 0 or slot > int(upgrades.rack):
		return false
	var location := "rack" if slot == 0 else "rack2"
	if not _running or _escort >= 0:
		return false
	var id := items.hand()
	return items.at(location) >= 0 if id < 0 else items.item(id).kind == "mug" and _hand_content() in ["empty", "dirty"] and _rack_count(location) < int(_rules.mug_count)

func _rack_count(location: String) -> int:
	var count := 0
	for item in items.snapshot().values():
		if item.location == location:
			count += 1
	return count

func rack_action(slot: int = 0) -> bool:
	var location := "rack" if slot == 0 else "rack2"
	if not can_rack_action(slot):
		return false
	var id := items.hand()
	if id >= 0:
		if items.item(id).kind != "mug" or _hand_content() not in ["empty", "dirty"]:
			return false
		items.set_content(id, "empty")
		items.place(location)
	else:
		if not items.pickup(items.at(location)):
			return false
	changed.emit()
	return true

func can_barrel_action(slot: int = 0) -> bool:
	if slot < 0 or slot > int(upgrades.barrel):
		return false
	var location := "barrel" if slot == 0 else "barrel2"
	if not _running or _escort >= 0 or (_pour_left if slot == 0 else _second_pour) > 0.0:
		return false
	if items.at(location) >= 0:
		return items.hand() < 0
	return items.hand() >= 0 and items.item(items.hand()).kind == "mug" and _hand_content() == "empty" and _state.get_coins() >= int(_rules.supply_price)

func barrel_action(slot: int = 0) -> bool:
	var location := "barrel" if slot == 0 else "barrel2"
	if not can_barrel_action(slot):
		return false
	var id := items.at(location)
	if id >= 0:
		if not items.pickup(id):
			return false
	else:
		if items.hand() < 0 or items.item(items.hand()).kind != "mug" or _hand_content() != "empty":
			return false
		if not _state.spend_coins(int(_rules.supply_price)):
			return false
		items.place(location)
		if slot == 0:
			_pour_left = float(_rules.pour_seconds)
		else:
			_second_pour = float(_rules.pour_seconds)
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
	if can_repair(seat):
		return true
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
		return false
	var patience_left := _tables[seat]
	items.place(location)
	_drinking[seat] = true
	_tables[seat] = float(_rules.drink_seconds)
	if progression and _rich.get(_occupants[seat], false):
		_tables[seat] = maxf(_tables[seat], patience_left)
		if patience_left > float(_rules.rich_coin_interval):
			_rich_next[seat] = _tables[seat] - float(_rules.rich_coin_interval)
			_rich_budget[seat] = ceili(patience_left / float(_rules.rich_coin_interval)) - 1
	_drink_duration[seat] = _tables[seat]
	_served += 1
	var amount := int(_rules.rich_price) if _rich.get(_occupants[seat], false) else int(_rules.beer_price)
	if progression:
		var percent := roundi(float(_rules.tip_max_percent) * clampf(patience_left / float(_rules.patience_seconds), 0.0, 1.0))
		var tip := roundi(amount * percent / 100.0)
		_spawn_payment(seat, amount + tip)
		tip_awarded.emit(seat, percent)
	else:
		_state.add_coins(amount)
	_state.set_hype(_state.get_hype() + float(_rules.hype_served) * (1.0 - float(_irritation[_occupants[seat]]) if progression else 1.0))
	changed.emit()
	return true

func _spawn_payment(seat: int, amount: int) -> void:
	var id := _payment_id
	_payment_id += 1
	payments[id] = amount
	payment_spawned.emit(id, seat, amount)

func _finish_guest(seat: int) -> void:
	_rich_next.erase(seat)
	_rich_budget.erase(seat)
	_drink_duration.erase(seat)
	var guest_id := _occupants[seat]
	var anger := float(_irritation.get(guest_id, 0.0))
	var drinking := _drinking[seat]
	var strong := bool(_strength.get(guest_id, false))
	_tables[seat] = -1.0
	_occupants[seat] = -1
	_drinking[seat] = false
	_irritation.erase(guest_id)
	_strength.erase(guest_id)
	_rich.erase(guest_id)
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
		if progression and _shift_left <= 0.0 and not _closing:
			request_close()
		for seat in _rich_next.keys():
			if _rich_next[seat] > 0.0 and _tables[seat] <= _rich_next[seat] + 0.000000001:
				_spawn_payment(seat, int(_rules.rich_coin_amount))
				_rich_budget[seat] -= 1
				if _rich_budget[seat] <= 0:
					_rich_next.erase(seat)
				else:
					_rich_next[seat] -= float(_rules.rich_coin_interval)
		for i in _tables.size():
			if _tables[i] >= 0.0 and _tables[i] <= 0.0:
				_finish_guest(i)
		for id in _queue.duplicate():
			if float(_queue_wait[id]) >= 1.0:
				_queue.erase(id)
				_queue_wait.erase(id)
				_strength.erase(id)
				_rich.erase(id)
				_lost += 1
				queue_departed.emit(id)
				_state.set_hype(_state.get_hype() - float(_rules.hype_lost))
		if _arrival_left <= 0.0:
			if not _closing:
				_enqueue()
			_arrival_left = float(_rules.arrival_seconds)
		if remaining <= 0.0:
			break
		var step := minf(remaining, _arrival_left)
		if progression and not _closing:
			step = minf(step, _shift_left)
		if _pour_left > 0.0:
			step = minf(step, _pour_left)
		if _second_pour > 0.0:
			step = minf(step, _second_pour)
		for id in _queue:
			step = minf(step, maxf(0.000000001, (1.0 - float(_queue_wait[id])) * float(_rules.queue_seconds)))
		for seat in _rich_next:
			if _rich_next[seat] > 0.0 and _tables[seat] > _rich_next[seat]:
				step = minf(step, _tables[seat] - float(_rich_next[seat]))
		for patience in _tables:
			if patience > 0.0:
				step = minf(step, patience)
		if _pour_left > 0.0:
			_pour_left = maxf(0.0, _pour_left - step)
			if _pour_left == 0.0:
				items.set_content(items.at("barrel"), "beer")
		if _second_pour > 0.0:
			_second_pour = maxf(0.0, _second_pour - step)
			if _second_pour == 0.0:
				items.set_content(items.at("barrel2"), "beer")
		for id in _queue:
			_queue_wait[id] = minf(1.0, float(_queue_wait[id]) + step / float(_rules.queue_seconds))
		for i in _tables.size():
			if _tables[i] > 0.0:
				if not _drinking[i]:
					_grow_irritation(_occupants[i], step)
				_tables[i] = maxf(0.0, _tables[i] - step)
		_arrival_left = maxf(0.0, _arrival_left - step)
		if progression:
			_shift_left = maxf(0.0, _shift_left - step)
		remaining = maxf(0.0, remaining - step)
	changed.emit()
	if progression and _closing and _escort < 0 and _walking.is_empty() and _occupants.count(-1) == _occupants.size():
		prepare()
