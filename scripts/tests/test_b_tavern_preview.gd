extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS | " if ok else "FAIL | ", label)

func _frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func _press_interact() -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	Input.parse_input_event(event)
	event = InputEventAction.new()
	event.action = "interact"
	Input.parse_input_event(event)

func _run() -> void:
	var packed := load("res://scenes/venue/TavernPreview.tscn") as PackedScene
	if packed == null:
		quit(1)
		return
	var scene = packed.instantiate()
	root.add_child(scene)
	if scene.get_script() == null or scene.get("camera_rig") == null:
		printerr("FAIL | preview script unavailable")
		quit(1)
		return
	await _frames(5)
	_check(not scene.service.is_running(), "starts closed")
	scene.player.position = Vector3(0.3, 0, -1.4)
	await _frames(3)
	_press_interact()
	await _frames(3)
	_check(scene.shop.visible, "E opens shop at counter")
	scene.shop_buttons["table"].pressed.emit()
	_check(scene.service.upgrades.table == 1 and scene.room.get_node("Furniture").get_child(2).visible, "purchase unlocks table visually")
	scene.open_button.pressed.emit()
	_check(scene.service.is_running() and not scene.shop.visible, "open button starts shift")
	scene.service.progression = false
	scene.service.stop()
	scene.service.start()
	scene.player.position = Vector3(0,0,4.8)
	scene.player.reset_physics_interpolation()
	await _frames(5)
	var rig = scene.camera_rig
	var player = scene.player
	_check(rig.camera.is_current() and rig.camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "perspective follow camera active")
	Input.action_press("jump")
	await _frames(8)
	Input.action_release("jump")
	_check(player.position.y > 0.2, "jump lifts player")
	await _frames(65)
	_check(player.is_on_floor() and absf(player.position.y) < 0.05, "jump lands on floor")
	var start: Vector3 = player.position
	Input.action_press("move_forward")
	await _frames(20)
	Input.action_release("move_forward")
	_check(player.position.z > start.z + 0.5, "forward movement relative to initial camera yaw")
	await _frames(40)
	_check(rig.global_position.distance_to(player.global_position + Vector3.UP * rig.PIVOT_HEIGHT) < 0.05, "camera settles on moving target")
	var old_yaw: float = rig.rotation.y
	rig.look_motion(Vector2(300, -100000))
	_check(rig.pitch == rig.MAX_PITCH and is_equal_approx(rig.rotation.y, old_yaw), "pitch clamps and yaw target does not snap")
	await _frames(45)
	_check(absf(angle_difference(rig.rotation.y, rig.yaw)) < 0.02 and absf(angle_difference(player.rotation.y, rig.yaw)) < 0.02, "camera and character smoothly align with look direction")
	rig.look_motion(Vector2(0, 100000))
	_check(rig.pitch == rig.MIN_PITCH, "downward pitch clamps")
	# Move against the west wall, looking east; camera should shorten instead of clipping.
	player.position = Vector3(-6.30, 0, -0.35)
	rig.yaw = -PI / 2.0
	rig.pitch = -0.32
	await _frames(55)
	_check(rig.arm.get_hit_length() < rig.arm.spring_length - 0.4, "camera arm shortens near wall")
	Input.action_press("move_back")
	await _frames(45)
	Input.action_release("move_back")
	_check(player.position.x >= -6.55, "character cannot walk through wall")
	# Strafe follows look without changing yaw; no horizontal camera lag.
	rig.yaw = 0.0
	await _frames(45)
	player.position = Vector3(0,0,3)
	player.reset_physics_interpolation()
	Input.action_press("move_right")
	await _frames(20)
	Input.action_release("move_right")
	_check(player.position.x > 0.5 and absf(angle_difference(player.rotation.y, 0.0)) < 0.01, "strafe does not rotate character")
	# Jump over the counter from the hall toward the work zone.
	player.position = Vector3(-2.1,0,-1.35)
	player.reset_physics_interpolation()
	await _frames(5)
	Input.action_press("jump")
	await _frames(9)
	Input.action_release("jump")
	Input.action_press("move_forward")
	await _frames(35)
	Input.action_release("move_forward")
	await _frames(40)
	_check(player.position.z < -3.3 and player.is_on_floor(), "jump crosses counter")
	# Geometry checks are independent of whether a contextual action is available.
	for i in scene.targets.size():
		player.position = scene.targets[i].position + (Vector3(0, 0, 0.9) if i >= 2 and i < 5 else Vector3.ZERO)
		await _frames(3)
		_check(scene._target_distance(i) <= scene.REACH, "reachable target %d" % i)
	# Wrong side of the rack/barrel and across the counter.
	for i in [0, 1]:
		var prop: Vector3 = scene.room.get_node("Kitchen/Rack" if i == 0 else "Kitchen/Barrel").position
		player.position = prop - Vector3(0, 0, 0.95)
		_check(is_inf(scene._target_distance(i)), "station back blocked %d" % i)
		player.position = prop + Vector3(1.2, 0, 0)
		_check(is_inf(scene._target_distance(i)), "station side blocked %d" % i)
	player.position = Vector3(0, 0, -1.7)
	_check(is_inf(scene._target_distance(1)), "barrel unreachable across counter")
	for z in [-3.5, -1.7]:
		player.position = Vector3(-2.1, 0, z)
		_check(scene._target_distance(3) <= scene.REACH, "counter accessible from either face")
	# Interact at exterior queue and seat, then complete a full item cycle.
	var state = root.get_node("GameState")
	root.get_node("PhaseManager").start_new_game()
	scene.service.start()
	var coins: int = state.get_coins()
	player.position = scene.entrance.position
	await _frames(3)
	_press_interact()
	await _frames(3)
	_check(scene.service.view().escort >= 0 and scene.entrance.position.z > 7.0, "exterior queue pickup")
	player.position = scene.targets[5].position
	scene.escort_model.position = player.position
	await _frames(3)
	_press_interact()
	await _frames(3)
	_check(scene.service.view().tables[0] > 0, "seat guest")
	# Check radial chair access from front, back, and lateral side.
	var chair: Vector3 = scene.guests[0].position
	for offset in [Vector3(0,0,1.1), Vector3(0,0,-1.1), Vector3(-1.1,0,0)]:
		player.position = chair + offset
		_check(scene._target_distance(5) <= scene.REACH, "chair radial access")
	for i in [0, 1, 1, 2, 2, 5]:
		player.position = scene.targets[i].position + (Vector3(0, 0, 0.9) if i >= 2 and i < 5 else Vector3.ZERO)
		await _frames(3)
		if i == 1 and scene.service.view().pour_left > 0:
			scene.service.advance(float(scene.service.rules().pour_seconds))
		_press_interact()
		await _frames(3)
	_check(scene.service.view().served == 1 and state.get_coins() == coins - int(scene.service.rules().supply_price) + int(scene.service.rules().beer_price), "complete sale through input")
	_check(scene.service.view().drinking[0], "guest stays to drink")
	scene.service.advance(float(scene.service.rules().drink_seconds))
	var floor_id: int = scene.service.items.at("floor")
	if floor_id >= 0:
		scene.service.pick_dropped(floor_id)
	else:
		player.position = scene.targets[5].position
		await _frames(3)
		_press_interact()
		await _frames(3)
	var id: int = scene.service.items.hand()
	_check(id >= 0 and scene.service.drop(), "drop dirty mug")
	await _frames(100)
	var model = scene.item_models[id]
	_check(model.location == "floor" and not model.freeze and model.position.y > -0.1 and model.position.y < 0.5, "physical dropped item rests on floor")
	# Q is charged until released, and launches the same item.
	scene.service.start()
	scene.service.rack_action()
	var charged_id: int = scene.service.items.hand()
	var q := InputEventKey.new()
	q.physical_keycode = KEY_Q
	q.pressed = true
	scene._unhandled_input(q)
	await _frames(80)
	_check(scene.service.items.hand() == charged_id and scene._charge >= 1.19, "Q hold charges without releasing")
	q.pressed = false
	scene._unhandled_input(q)
	_check(scene.service.items.hand() < 0 and scene.item_models[charged_id].linear_velocity.length() > 8.0, "Q release launches charged item")
	# Angry guest throws from table, not player, and the mug remains recoverable.
	scene.service.start()
	scene.service.pick_guest()
	scene.service.seat_guest(0)
	scene.service.advance(3.0)
	scene.service.rack_action()
	scene.service.barrel_action()
	scene.service.advance(float(scene.service.rules().pour_seconds))
	scene.service.barrel_action()
	scene.service.seat_action(0)
	var thrown_id: int = scene.service.items.at("seat:0")
	player.position = Vector3(0, 0, 7.8)
	scene.service.advance(float(scene.service.rules().drink_seconds))
	var thrown_model = scene.item_models[thrown_id]
	_check(thrown_model.location == "floor" and not thrown_model.freeze and thrown_model.position.distance_to(scene.guests[0].position) < 3.0, "throw originates at guest table")
	await _frames(100)
	_check(thrown_model.position.y > -0.1 and thrown_model.position.y < 0.5, "thrown dish lands on floor")
	# Queue advances without swapping model identity or teleporting.
	scene.service.start()
	var next_id: int = scene.service.view().queue[1]
	var slot: int = scene.queue_ids.find(next_id)
	var old_pos: Vector3 = scene.queue_models[slot].position
	scene.service.pick_guest()
	_check(scene.queue_ids.find(next_id) == slot and scene.queue_models[slot].position == old_pos, "queue preserves identity and initial position")
	await _frames(35)
	_check(scene.queue_models[slot].position.z < old_pos.z - 0.5, "queue advances gradually")
	# Two adjacent actionable seats: camera direction cannot change selection.
	scene.service.start()
	scene.service.pick_guest()
	scene.escort_model.position = scene.guests[0].position
	player.position = scene.guests[0].position + Vector3(0, 0, 1)
	scene._find_target()
	_check(scene._nearest == 5, "select first chair")
	var midpoint: Vector3 = (scene.guests[0].position + scene.guests[1].position) * 0.5
	player.position = midpoint + Vector3(0.05, 0, 0.9)
	scene.escort_model.position = player.position
	scene._find_target()
	_check(scene._nearest == 5, "hysteresis keeps selected chair near midpoint")
	rig.yaw += PI
	scene._find_target()
	_check(scene._nearest == 5, "camera rotation does not switch chair")
	player.position = scene.guests[1].position + Vector3(0, 0, 1)
	scene.escort_model.position = player.position
	scene._find_target()
	_check(scene._nearest == 6, "clearly closer chair wins")
	# Actual progression scene: two upgrades, physical payment, collection.
	scene.service.stop()
	scene.service.progression = true
	state.add_coins(100)
	_check(scene.service.buy_upgrade("rack") and scene.service.buy_upgrade("barrel"), "buy extra working stations")
	scene.service.start()
	_check(scene.extra_rack.visible and scene.extra_barrel.visible, "new stations visible")
	scene.service.pick_guest()
	scene.service.seat_guest(0)
	scene.service.rack_action(1)
	scene.service.barrel_action(1)
	scene.service.advance(float(scene.service.rules().pour_seconds))
	scene.service.barrel_action(1)
	var money: int = state.get_coins()
	scene.service.seat_action(0)
	_check(state.get_coins() == money and scene.coin_models.size() == 1, "payment exists as physical coin, not balance")
	var payment: int = scene.coin_models.keys()[0]
	var payout: int = scene.service.payments[payment]
	_check(payout > int(scene.service.rules().beer_price) and scene._tip_labels[0].visible, "tip label and bonus payment")
	var coin: RigidBody3D = scene.coin_models[payment]
	_check(coin.linear_velocity.length() > 1.0 and not coin.freeze, "payment launches from guest")
	player.position = Vector3(0, 0, 2)
	coin.position = player.position + Vector3.UP * 0.4
	scene._collect_nearby()
	_check(state.get_coins() == money + payout and not scene.coin_models.has(payment), "physical coin collected once")
	scene._collect_nearby()
	_check(state.get_coins() == money + payout, "cannot double collect coin")
	scene.service.request_close()
	scene.service.advance(float(scene.service.rules().patience_seconds) + 1)
	_check(not scene.service.is_running() and scene.extra_barrel.visible, "closed shift keeps purchased equipment")
	# Actual size and repair interactions.
	scene.service.start()
	var front_model = scene._front_queue_model()
	var height: float = front_model._body.mesh.height
	scene.service.pick_guest()
	scene.service.seat_guest(0)
	_check(is_equal_approx(scene.guests[0]._body.mesh.height, height), "guest keeps height when seated")
	scene.service.advance(float(scene.service.rules().patience_seconds))
	_check(scene.service.seat_broken(0), "timeout damages furniture")
	player.position = scene.targets[5].position
	await _frames(3)
	scene._find_target()
	var e := InputEventAction.new()
	e.action = "interact"
	e.pressed = true
	scene._unhandled_input(e)
	await _frames(35)
	_check(scene.service.seat_broken(0) and scene.service.repair_progress(0) > 0, "holding E progresses repair")
	e.pressed = false
	scene._unhandled_input(e)
	_check(scene.service.seat_broken(0) and scene.service.repair_progress(0) == 0, "release cancels repair")
	e.pressed = true
	scene._unhandled_input(e)
	await _frames(130)
	_check(not scene.service.seat_broken(0), "full hold repairs furniture")
	e.pressed = false
	scene._unhandled_input(e)
	# Style presets are visual only and can be toggled without losing state.
	var before_style: Dictionary = scene.service.view()
	var before_player: Vector3 = player.position
	var before_height: float = scene.player_model._body.mesh.height
	var head: MeshInstance3D = scene.player_model._parts[0].node
	var smooth_mesh: Mesh = head.mesh
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F2
	key.pressed = true
	scene._unhandled_input(key)
	_check(scene.polygonal_style and head.mesh != smooth_mesh, "F2 switches to actual faceted geometry")
	_check(scene.service.view() == before_style and player.position == before_player and scene.player_model._body.mesh.height == before_height, "style switch preserves gameplay and dimensions")
	scene._unhandled_input(key)
	_check(not scene.polygonal_style and head.mesh == smooth_mesh, "switch back reuses cached soft geometry")
	scene.queue_free()
	await process_frame
	print("B-PREVIEW: ", "ALL OK" if failures == 0 else "%d FAILED" % failures)
	quit(0 if failures == 0 else 1)
