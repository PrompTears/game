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
	check(not s.buy() and not s.pour() and not s.take() and not s.serve(0), "closed shift rejects actions")
	s.start()
	check(s.view().queue.size() == int(rules.initial_guests) and s.view().tables.count(-1.0) == 3, "guests queue rather than auto-seat")
	var first: int = s.view().queue[0]
	check(s.pick_guest() and s.view().escort == first and not s.pick_guest(), "FIFO and single escort")
	check(not s.seat_guest(-1) and not s.seat_guest(3), "invalid seats rejected")
	check(s.seat_guest(0) and s.view().occupants[0] == first and not s.seat_guest(1), "seat exactly once")
	check(s.pick_guest() and not s.seat_guest(0) and s.seat_guest(1), "occupied seat rejected")
	check(not s.pour() and not s.take() and not s.serve(0), "empty stock and hands reject actions")
	check(s.buy() and state.get_coins() == coins - int(rules.supply_price), "purchase debits coins")
	check(s.pour() and not s.pour() and not s.take(), "pour consumes stock, no duplicate or premature pickup")
	s.advance(float(rules.pour_seconds))
	check(s.take() and not s.take() and not s.pour(), "one mug can be carried")
	check(not s.serve(-1) and not s.serve(3) and not s.serve(2), "invalid or empty tables rejected")
	check(s.serve(0) and not s.serve(0), "one sale per guest and mug")
	check(state.get_coins() == coins - int(rules.supply_price) + int(rules.beer_price), "correct revenue and profit")
	check(state.get_hype() == float(rules.hype_served), "successful service raises hype")
	s.advance(float(rules.patience_seconds) + 1.0)
	check(s.view().lost == 1 and state.get_hype() == maxf(0.0, float(rules.hype_served) - float(rules.hype_lost)), "patience expires and hype decreases once")
	check(s.view().tables.size() == 3, "seating capacity fixed")
	check(s.view().queue.size() <= int(rules.queue_capacity), "queue capacity bounded")
	for i in 3:
		check(s.pick_guest() and s.seat_guest(i), "fill seat %d" % i)
	check(not s.pick_guest(), "full hall rejects pickup")
	var before := s.view()
	s.advance(NAN)
	s.advance(-1.0)
	check(s.view() == before, "invalid elapsed time ignored")
	s.stop()
	check(not s.buy() and not s.take() and not s.serve(0), "stop prevents stale actions")
	phases.start_new_game()
	s.start()
	state.spend_coins(state.get_coins())
	check(not s.buy() and state.get_ingredients().is_empty(), "insufficient funds do not create stock")
	state.add_coins(1000)
	for i in int(rules.stock_capacity):
		check(s.buy(), "stock purchase %d" % i)
	var full_coins: int = state.get_coins()
	check(not s.buy() and state.get_coins() == full_coins, "full stock does not debit coins")
	print("B-TAVERN: ", "ALL OK" if failures == 0 else "%d FAILED" % failures)
	quit(0 if failures == 0 else 1)
