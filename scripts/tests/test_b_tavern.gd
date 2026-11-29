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
	check(s.view().tables[0] == rules.patience_seconds, "first guest arrives immediately")
	check(not s.pour() and not s.take() and not s.serve(0), "empty stock and hands reject actions")
	check(s.buy() and state.get_coins() == coins - int(rules.supply_price), "purchase debits coins")
	check(s.pour() and not s.pour() and not s.take(), "pour consumes stock, no duplicate or premature pickup")
	s.advance(float(rules.pour_seconds))
	check(s.take() and not s.take() and not s.pour(), "one mug can be carried")
	check(not s.serve(-1) and not s.serve(3) and not s.serve(1), "invalid or empty tables rejected")
	check(s.serve(0) and not s.serve(0), "one sale per guest and mug")
	check(state.get_coins() == coins - int(rules.supply_price) + int(rules.beer_price), "correct revenue and profit")
	check(state.get_hype() == float(rules.hype_served), "successful service raises hype")
	s.advance(60.0)
	check(s.view().lost > 0 and state.get_hype() == 0.0, "patience expires and hype clamps")
	check(s.view().tables.size() == 3, "seating capacity fixed")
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
