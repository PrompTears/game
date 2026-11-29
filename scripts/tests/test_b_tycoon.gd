extends SceneTree
const SERVICE = preload("res://scripts/systems/tavern_service.gd")
var failures := 0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, label: String) -> void:
	print("PASS | " if ok else "FAIL | ", label)
	if not ok:
		failures += 1
func _run() -> void:
	var state = root.get_node("GameState")
	root.get_node("PhaseManager").start_new_game()
	var s := SERVICE.new(state, 6)
	s.progression = true
	s.prepare()
	var rules := s.rules()
	check(not s.is_running() and s.view().queue.is_empty(), "closed preparation")
	s.advance(300)
	check(s.view().queue.is_empty(), "no guests before opening")
	check(not s.seat_unlocked(4) and not s.buy_upgrade("invalid"), "locked table and unknown upgrade")
	var before: int = state.get_coins()
	check(s.buy_upgrade("table") and s.seat_unlocked(4) and not s.buy_upgrade("table"), "table unlocked once")
	check(state.get_coins() == before - int(rules.upgrade_prices.table), "exact purchase price")
	check(s.buy_upgrade("rack") and s.buy_upgrade("barrel") and s.buy_upgrade("decor"), "buy equipment and decor")
	check(state.get_hype() == float(rules.decor_hype), "decor sets base hype")
	state.add_coins(50)
	s.start()
	check(s.is_running() and not s.buy_upgrade("decor"), "no purchases during service")
	check(s.items.snapshot().size() == 2 * int(rules.mug_count), "extra rack adds mugs")
	check(s.rack_action(0) and s.barrel_action(0) and s.rack_action(1) and s.barrel_action(1), "parallel barrels and independent racks")
	s.advance(float(rules.pour_seconds))
	check(s.items.item(s.items.at("barrel")).content == "beer" and s.items.item(s.items.at("barrel2")).content == "beer", "both pours finish")
	check(s.pick_guest() and s.seat_guest(0) and s.barrel_action(0), "prepare first sale")
	before = state.get_coins()
	check(s.seat_action(0) and state.get_coins() == before and s.payments.size() == 1, "sale spawns payment instead of auto credit")
	var id: int = s.payments.keys()[0]
	check(s.collect_payment(id) and not s.collect_payment(id) and state.get_coins() == before + int(rules.beer_price) + roundi(float(rules.beer_price) * float(rules.tip_max_percent) / 100.0), "payment collected exactly once")
	state.set_hype(100.0)
	s.advance(float(rules.arrival_seconds))
	var rich_id: int = -1
	for guest in s.view().queue:
		if s.view().rich[guest]:
			rich_id = guest
	check(rich_id >= 0, "high hype unlocks wealthy guest")
	while not s.view().queue.is_empty() and s.view().queue[0] != rich_id:
		if not s.pick_guest():
			break
		for free in range(1, 3):
			if s.can_seat_guest(free):
				s.seat_guest(free)
				break
	check(s.pick_guest() and s.seat_guest(3) and s.barrel_action(1) and s.seat_action(3), "serve wealthy guest")
	check(s.payments.values().has(int(rules.rich_price) + roundi(float(rules.rich_price) * float(rules.tip_max_percent) / 100.0)), "wealthy guest pays premium")
	var expected_bonus := ceili(float(rules.patience_seconds) / float(rules.rich_coin_interval)) - 1
	s.advance(float(rules.rich_coin_interval) - 0.01)
	check(s.payments.size() == 1, "no early bonus coin")
	s.advance(0.01)
	check(s.payments.size() == 2 and s.payments.values().has(int(rules.rich_coin_amount)), "rich guest emits timed bonus")
	s.request_close()
	check(s.view().queue.is_empty(), "close clears queue")
	s.advance(float(rules.patience_seconds) + 1.0)
	check(not s.is_running() and s.upgrades.barrel == 1 and s.payments.size() == 1 + expected_bonus, "closure retains upgrades and uncollected payment")
	s.start()
	check(state.get_hype() == float(rules.decor_hype) and s.items.snapshot().size() == 12, "next shift retains decor and equipment")
	s.advance(float(rules.shift_seconds))
	check(not s.is_running(), "automatic closing")
	state.spend_coins(state.get_coins())
	var empty_shop := SERVICE.new(state, 6)
	empty_shop.progression = true
	check(not empty_shop.buy_upgrade("table"), "cannot buy with no money")
	state.add_coins(int(rules.upgrade_prices.table))
	check(not empty_shop.buy_upgrade("table") and not empty_shop.seat_unlocked(4), "purchase preserves one beer supply cost")
	var dispatch := SERVICE.new(state, 6)
	dispatch.progression = true
	dispatch.start()
	var front: int = dispatch.view().queue[0]
	check(not dispatch.dispatch_guest(4,front) and not dispatch.dispatch_guest(0,front+1), "reject locked seat and stale guest")
	check(dispatch.dispatch_guest(0,front) and not dispatch.seat_available(0), "reserve seat directly")
	check(dispatch.view().tables[0] < 0 and dispatch.view().escort < 0, "no order timer or escort during walk")
	dispatch.advance(5.0)
	check(dispatch.view().tables[0] < 0 and dispatch.view().walking[0] == front, "reservation persists")
	check(not dispatch.arrive_guest(0,front+1) and dispatch.arrive_guest(0,front), "only assigned guest can arrive")
	check(dispatch.view().tables[0] == float(rules.patience_seconds), "arrival begins fresh order")
	print("B-TYCOON: ", "ALL OK" if failures == 0 else "%d FAILED" % failures)
	quit(0 if failures == 0 else 1)
