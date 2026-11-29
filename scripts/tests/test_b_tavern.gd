extends SceneTree

const SERVICE = preload("res://scripts/systems/tavern_service.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS | " if ok else "FAIL | ", label)

func _run() -> void:
	var state = root.get_node("GameState")
	var phases = root.get_node("PhaseManager")
	phases.start_new_game()
	var s := SERVICE.new(state, 3)
	var rules := s.rules()
	var coins: int = state.get_coins()
	check(not s.rack_action() and not s.barrel_action() and not s.drop(), "closed shift")
	s.start()
	check(s.view().queue.size() == int(rules.initial_guests), "initial queue")
	var first: int = s.view().queue[0]
	check(s.pick_guest() and s.view().escort == first and not s.pick_guest(), "FIFO escort")
	check(not s.rack_action() and not s.seat_guest(-1), "escort restrictions")
	check(s.seat_guest(0) and not s.seat_guest(1), "seat once")
	check(s.pick_guest() and not s.seat_guest(0) and s.seat_guest(1), "occupied seat")
	check(not s.barrel_action() and s.rack_action(), "empty mug required")
	var id: int = s.items.hand()
	check(id >= 0 and not s.pick_guest(), "one active item")
	check(s.barrel_action() and s.items.hand() == -1 and s.items.at("barrel") == id, "place mug in barrel")
	check(not s.barrel_action(), "cannot interrupt pour")
	check(state.get_coins() == coins - int(rules.supply_price), "charge once")
	s.advance(float(rules.pour_seconds))
	check(s.items.item(id).content == "beer" and s.barrel_action(), "same mug filled and picked up")
	check(s.counter_action(0) and s.items.hand() == -1, "put on counter")
	check(s.rack_action() and not s.counter_action(0), "cannot swap held item")
	check(s.drop() and s.counter_action(0) and s.items.hand() == id, "drop then pick")
	check(not s.pick_dropped(s.items.at("floor")), "occupied hand blocks pickup")
	check(not s.seat_action(2) and s.seat_action(0), "serve occupied seat only")
	check(s.items.at("seat:0") == id and s.items.item(id).content == "beer" and s.view().drinking[0], "guest drinks at occupied seat")
	check(not s.seat_action(0), "cannot steal drink")
	s.advance(float(rules.drink_seconds))
	check(s.items.at("seat:0") == id and s.items.item(id).content == "dirty", "calm guest leaves dirty mug")
	check(not s.seat_guest(0) and s.seat_action(0) and s.rack_action(), "clear and return dirty mug")
	check(state.get_coins() == coins - int(rules.supply_price) + int(rules.beer_price), "profit")
	s.advance(float(rules.patience_seconds) + 1.0)
	check(s.view().lost == 1, "patience expiry")
	check(s.view().queue.size() <= int(rules.queue_capacity), "queue bounded")
	check(s.pick_dropped(s.items.at("floor")) and s.rack_action(), "recover dropped mug")
	check(s.items.snapshot().size() == int(rules.mug_count), "no item duplication")
	s.start()
	check(s.items.hand() == -1 and s.items.at("floor") == -1, "reset removes stale items")
	state.spend_coins(state.get_coins())
	check(s.rack_action() and not s.barrel_action() and s.items.hand() >= 0, "insufficient funds retains mug")
	s.stop()
	check(s.items.snapshot().is_empty() and not s.rack_action(), "stop clears items")
	# Threshold boundaries, carried anger and drink-time independence.
	for wait in [17.99, 18.0, 18.01]:
		phases.start_new_game()
		s.start()
		var guest_id: int = s.view().queue[0]
		s.advance(wait - float(rules.pour_seconds))
		var queued: float = s.view().irritation[guest_id]
		check(queued > 0.0 and s.pick_guest() and s.seat_guest(0), "queue accumulates irritation")
		check(is_equal_approx(s.view().irritation[guest_id], queued), "anger survives seating")
		check(s.rack_action() and s.barrel_action(), "prepare drink for threshold case")
		s.advance(float(rules.pour_seconds))
		check(s.barrel_action() and s.seat_action(0), "serve threshold guest")
		var anger: float = s.view().irritation[guest_id]
		s.advance(float(rules.drink_seconds) * 0.5)
		check(is_equal_approx(s.view().irritation[guest_id], anger) and s.view().drinking[0], "anger freezes while drinking")
		s.advance(float(rules.drink_seconds) * 0.5)
		var thrown: bool = wait >= float(rules.irritation_seconds) * float(rules.throw_threshold)
		check((s.items.at("floor") >= 0) == thrown and (s.items.at("seat:0") >= 0) != thrown, "throw boundary %.2f seconds" % wait)
		check(s.view().tables[0] < 0 and not s.view().irritation.has(guest_id) and s.items.snapshot().size() == int(rules.mug_count), "depart and preserve item count")
	print("B-TAVERN: ", "ALL OK" if failures == 0 else "%d FAILED" % failures)
	quit(0 if failures == 0 else 1)
