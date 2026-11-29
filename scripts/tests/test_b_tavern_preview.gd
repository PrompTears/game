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
	_check(rig.global_position.distance_to(player.global_position + Vector3.UP * 1.45) < 0.05, "camera settles on moving target")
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
	# Check every station is reachable from its marker and has a valid action index.
	for i in scene.targets.size():
		player.position = scene.targets[i].position + (Vector3(0, 0, 0.9) if i >= 2 and i < 5 else Vector3.ZERO)
		await _frames(3)
		_check(scene._nearest == i, "interaction target %d" % i)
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
	for i in [0, 1, 1, 2, 2, 5]:
		player.position = scene.targets[i].position + (Vector3(0, 0, 0.9) if i >= 2 and i < 5 else Vector3.ZERO)
		await _frames(3)
		if i == 1 and scene.service.view().pour_left > 0:
			scene.service.advance(float(scene.service.rules().pour_seconds))
		_press_interact()
		await _frames(3)
	_check(scene.service.view().served == 1 and state.get_coins() == coins - int(scene.service.rules().supply_price) + int(scene.service.rules().beer_price), "complete sale through input")
	player.position = scene.targets[5].position
	await _frames(3)
	_press_interact()
	await _frames(3)
	var id: int = scene.service.items.hand()
	_check(id >= 0 and scene.service.drop(), "drop dirty mug")
	await _frames(100)
	var model = scene.item_models[id]
	_check(model.location == "floor" and not model.freeze and model.position.y > -0.1 and model.position.y < 0.5, "physical dropped item rests on floor")
	scene.queue_free()
	await process_frame
	print("B-PREVIEW: ", "ALL OK" if failures == 0 else "%d FAILED" % failures)
	quit(0 if failures == 0 else 1)
