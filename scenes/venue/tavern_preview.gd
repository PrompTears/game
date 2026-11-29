extends Node3D
## Independent B-side preview. Shared player integration comes later.
const ROOM = preload("res://scenes/venue/TavernRoom.tscn")
const SERVICE = preload("res://scripts/systems/tavern_service.gd")
const FOLLOW_CAMERA = preload("res://scenes/venue/tavern_follow_camera.gd")
const PERSON = preload("res://scenes/venue/tavern_person.gd")
const ITEM = preload("res://scenes/venue/tavern_item.gd")
const BUBBLE = preload("res://scenes/venue/tavern_bubble.gd")
const PROGRESS = preload("res://scenes/venue/guest_progress.gd")
const SWITCH_MARGIN := 0.30
const SPEED := 4.8
const REACH := 1.5
const RADIUS := 0.26
const SEAT_START := 5
var service: TavernService
var room: Node3D
var player: CharacterBody3D
var player_model: Node3D
var camera_rig: Node3D
var targets: Array[Node3D] = []
var guests: Array[Node3D] = []
var queue_models: Array[Node3D] = []
var queue_ids: Array[int] = []
var queue_goals: Array[Vector3] = []
var _chair_parts: Dictionary = {}
var _table_parts: Dictionary = {}
var escort_model: Node3D
var entrance: Node3D
var _last_escort := -1
var _trail: Array[Vector3] = []
var hud: Label
var pause_label: Label
var bubble: Node3D
var stream: MeshInstance3D
var item_models: Dictionary = {}
var _nearest := -1
var _dropped := -1
var _paused := false
var _rules: Dictionary
var _last_items: Dictionary = {}
var guest_bubbles: Array[MeshInstance3D] = []
var queue_bubbles: Array[MeshInstance3D] = []
var escort_bubble: MeshInstance3D
var departures: Array[Dictionary] = []
var _pickup_origin := Vector3.ZERO

func _ready() -> void:
	get_tree().set_physics_interpolation_enabled(true)
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	PhaseManager.start_new_game()
	PhaseManager.go_to_phase(PhaseManager.Phase.TAVERN)
	room = ROOM.instantiate()
	add_child(room)
	for path in ["Stations/Rack", "Stations/Barrel", "Stations/Counter0", "Stations/Counter1", "Stations/Counter2"]:
		targets.append(room.get_node(path))
	for seat in room.get_node("Tables").get_children():
		targets.append(seat)
	entrance = room.get_node("Entrance")
	targets.append(entrance)
	_make_counter_slots()
	_cache_furniture()
	_make_colliders()
	_make_player()
	camera_rig = FOLLOW_CAMERA.new()
	add_child(camera_rig)
	camera_rig.yaw = PI
	camera_rig.setup(player)
	player.rotation.y = camera_rig.yaw
	player.reset_physics_interpolation()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in range(targets.size() - SEAT_START - 1):
		var guest = PERSON.new()
		add_child(guest)
		guest.position = targets[i + SEAT_START].position - Vector3(0, 0, 1.15)
		guest.setup(Color("b49ac7"), true)
		guest_bubbles.append(_progress_icon(guest, 1.8))
		guests.append(guest)
	_make_hud()
	service = SERVICE.new(GameState, guests.size())
	_rules = service.rules()
	for i in int(_rules.queue_capacity):
		var model = PERSON.new()
		add_child(model)
		model.setup(Color("b49ac7"))
		model.position = entrance.position + Vector3(0, 0, i * 0.85)
		model.rotation.y = 0.0
		queue_models.append(model)
		queue_ids.append(-1)
		queue_goals.append(model.position)
		queue_bubbles.append(_progress_icon(model, 2.12))
	escort_model = PERSON.new()
	add_child(escort_model)
	escort_model.setup(Color("b49ac7"))
	escort_model.visible = false
	escort_bubble = _progress_icon(escort_model, 2.12)
	bubble = BUBBLE.new()
	add_child(bubble)
	_make_stream()
	service.changed.connect(_refresh)
	service.dish_thrown.connect(_throw_dish)
	service.guest_departed.connect(_depart_guest)
	service.shift_reset.connect(_reset_views)
	service.queue_departed.connect(_depart_queue)
	service.furniture_changed.connect(_refresh_furniture)
	EventBus.resources_changed.connect(_refresh)
	EventBus.hype_changed.connect(func(_value: float): _refresh())
	service.start()

func _ratio(state: Dictionary, id: int) -> float:
	return 1.0 if state.strength.get(id, false) else float(_rules.weak_height_ratio)

func _front_queue_model() -> Node3D:
	var queue: Array = service.view().queue
	if queue.is_empty():
		return null
	var i := queue_ids.find(queue[0])
	return queue_models[i] if i >= 0 else null

func _sync_queue(state: Dictionary) -> void:
	for i in queue_ids.size():
		if queue_ids[i] >= 0 and not state.queue.has(queue_ids[i]):
			queue_ids[i] = -1
			queue_models[i].hide()
	for index in state.queue.size():
		var id: int = state.queue[index]
		var i := queue_ids.find(id)
		var goal := entrance.position + Vector3(0, 0, index * 0.85)
		if i < 0:
			i = queue_ids.find(-1)
			if i < 0:
				continue
			queue_ids[i] = id
			queue_models[i].position = goal if index < int(_rules.initial_guests) and state.queue_wait[id] == 0.0 and id < int(_rules.initial_guests) else entrance.position + Vector3(0, 0, minf(5.2, (index + 1) * 0.85))
			queue_models[i].reset_physics_interpolation()
			queue_models[i].set_size_ratio(_ratio(state, id))
		queue_goals[i] = goal
		queue_models[i].show()
		queue_bubbles[i].position.y = queue_models[i].body_top + 0.36
		queue_bubbles[i].update_status("queue", state.queue_wait[id])

func _update_queue(delta: float) -> void:
	for i in queue_ids.size():
		if queue_ids[i] >= 0:
			queue_models[i].position = queue_models[i].position.move_toward(queue_goals[i], float(_rules.queue_move_speed) * delta)

func _depart_queue(id: int) -> void:
	var i := queue_ids.find(id)
	if i < 0:
		return
	var model = PERSON.new()
	add_child(model)
	model.setup(Color("b49ac7"), false, queue_models[i].body_top / 1.75)
	model.position = queue_models[i].position
	model.reset_physics_interpolation()
	departures.append({"node": model, "path": [model.position + Vector3(-1.5, 0, 0), Vector3(-2.5, 0, 12.8)]})

func _make_counter_slots() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("c5e1cc")
	mat.roughness = 0.9
	for i in range(2, SEAT_START):
		var pad := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.88, 0.018, 0.68)
		pad.mesh = mesh
		pad.material_override = mat
		room.add_child(pad)
		pad.position = targets[i].position + Vector3.UP * 1.09

func _cache_furniture() -> void:
	for i in room.get_node("Furniture").get_child_count():
		var table: Node3D = room.get_node("Furniture").get_child(i)
		for part in table.get_children():
			if not part is MeshInstance3D:
				continue
			var name_text := str(part.name)
			var key := i * 2 + (1 if name_text.ends_with("Right") else 0)
			var storage := _chair_parts if name_text.begins_with("Seat") else _table_parts
			if not name_text.begins_with("Seat"):
				key = i
			if not storage.has(key):
				storage[key] = []
			storage[key].append({"node": part, "pose": part.transform})

func _refresh_furniture() -> void:
	if service == null:
		return
	var state := service.view()
	for storage in [_chair_parts, _table_parts]:
		var damaged: Dictionary = state.broken_chairs if storage == _chair_parts else state.broken_tables
		for key in storage:
			for part in storage[key]:
				var node: Node3D = part.node
				node.transform = part.pose
				if damaged.has(key):
					node.rotation.z += 0.48
					node.position.y = minf(node.position.y, 0.23)

func _progress_icon(parent: Node3D, height: float) -> MeshInstance3D:
	var icon = PROGRESS.new()
	parent.add_child(icon)
	icon.position.y = height
	return icon

func _reset_views() -> void:
	for model in item_models.values():
		model.queue_free()
	item_models.clear()
	_last_items.clear()
	_last_escort = -1
	escort_model.hide()
	_trail.clear()
	for entry in departures:
		entry.node.queue_free()
	departures.clear()
	_nearest = -1
	_dropped = -1
	queue_ids.fill(-1)
	_refresh_furniture()

func _throw_dish(seat: int, id: int) -> void:
	if not item_models.has(id):
		return
	var model = item_models[id]
	var origin := _slot_position("seat:%d" % seat, 0) + Vector3.UP * 0.2
	# Launch from the guest's table, toward the free aisle, never from the player.
	model.release(origin, Vector3(0.35 if origin.x < 0.0 else -0.35, 0, 1).normalized())

func _depart_guest(seat: int, _id: int) -> void:
	var model = PERSON.new()
	add_child(model)
	model.setup(Color("b49ac7"), false, (guests[seat].body_top - 0.48) / 0.92)
	model.position = guests[seat].position
	model.reset_physics_interpolation()
	var approach: Vector3 = targets[SEAT_START + seat].position
	departures.append({"node": model, "path": [approach, Vector3(0, 0, approach.z), Vector3(0, 0, 7.8), Vector3(-2.5, 0, 12.8)]})

func _update_departures(delta: float) -> void:
	for i in range(departures.size() - 1, -1, -1):
		var entry := departures[i]
		var model: Node3D = entry.node
		var path: Array = entry.path
		model.position = model.position.move_toward(path[0], 3.0 * delta)
		if model.position.distance_to(path[0]) < 0.02:
			path.pop_front()
		if path.is_empty():
			model.queue_free()
			departures.remove_at(i)

func _make_player() -> void:
	player = CharacterBody3D.new()
	player.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	player.collision_layer = 2
	player.collision_mask = 1 | 8
	add_child(player)
	player.position = Vector3(0, 0, 4.8)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS * 0.75
	shape.height = 1.75 * 0.75
	collision.shape = shape
	collision.position.y = shape.height * 0.5
	player.add_child(collision)
	player_model = PERSON.new()
	player.add_child(player_model)
	player_model.setup(Color("4d9e9b"), false, 0.75)

func _box(pos: Vector3, size: Vector3, layer: int = 1) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	add_child(body)
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

func _make_colliders() -> void:
	for wall in room.get_node("Room").get_children():
		_box(wall.position, wall.scale, 8 if wall.name == "Floor" else 1)
	# Exterior platform is walkable through the real doorway.
	_box(Vector3(-6.85, 1.7, 10.5), Vector3(0.3, 3.4, 7))
	_box(Vector3(6.85, 1.7, 10.5), Vector3(0.3, 3.4, 7))
	_box(Vector3(0, 1.7, 13.85), Vector3(14, 3.4, 0.3))
	for table in room.get_node("Furniture").get_children():
		var pos: Vector3 = table.position
		_box(pos + Vector3(0, 0.5, 0), Vector3(2.5, 1.0, 1.33))
	for path in ["Kitchen/Rack", "Kitchen/Barrel"]:
		var pos: Vector3 = room.get_node(path).position
		_box(pos + Vector3(0, 0.55, 0), Vector3(1.95, 1.1, 1.15))
	var counter: Node3D = room.get_node("Kitchen/Counter")
	_box(counter.position + Vector3(0, 0.54, 0), Vector3(8.1, 1.08, 1.05))
	for part in ["LeftPost", "RightPost", "Header", "DoorPost"]:
		var mesh: MeshInstance3D = counter.get_node(part)
		# Soft meshes have unit scale; derive bounds from geometry.
		_box(counter.position + mesh.position, mesh.mesh.get_aabb().size * mesh.scale.abs())

func _make_stream() -> void:
	stream = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.025
	mesh.bottom_radius = 0.025
	mesh.height = 0.32
	stream.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("e0b05a")
	stream.material_override = mat
	add_child(stream)
	stream.position = room.get_node("Kitchen/Barrel").position + Vector3(0, 1.36, 0.53)
	stream.hide()

func _make_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	layer.add_child(panel)
	panel.position = Vector2(16, 16)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 1, 1, 0.95)
	style.border_color = Color("b9a587")
	style.set_border_width_all(0)
	style.set_corner_radius_all(14)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)
	hud = Label.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Ubuntu", "Ubuntu Sans", "DejaVu Sans"])
	font.font_weight = 700
	hud.add_theme_font_override("font", font)
	hud.add_theme_font_size_override("font_size", 25)
	hud.add_theme_color_override("font_color", Color("354743"))
	panel.add_child(hud)
	pause_label = Label.new()
	layer.add_child(pause_label)
	pause_label.text = "ПАУЗА"
	pause_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pause_label.hide()

func _physics_process(delta: float) -> void:
	if _paused:
		return
	var direction := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	player.rotation.y = lerp_angle(player.rotation.y, camera_rig.yaw, 1.0 - exp(-camera_rig.TURN_RATE * delta))
	var velocity: Vector3 = camera_rig.move_direction(direction) * SPEED
	player.velocity.x = velocity.x
	player.velocity.z = velocity.z
	if player.is_on_floor():
		if Input.is_action_just_pressed("jump"):
			player.velocity.y = 6.5
		else:
			player.velocity.y = -0.1
	else:
		player.velocity.y -= 16.0 * delta
	player.move_and_slide()
	player_model.visible = camera_rig.distance_to_player() > 0.70
	_update_queue(delta)
	_update_escort(delta)
	_update_departures(delta)
	_find_target()
	service.advance(delta)

## Only actionable candidates participate. Camera yaw never affects target choice.
func _action_available(index: int) -> bool:
	if index == targets.size() - 1:
		return service.can_pick_guest() and _front_queue_model() != null
	if index == 0:
		return service.can_rack_action()
	if index == 1:
		return service.can_barrel_action()
	if index < SEAT_START:
		return service.can_counter_action(index - 2)
	return service.can_seat_action(index - SEAT_START) and (service.view().escort < 0 or escort_model.position.distance_to(player.position) <= 2.0)

func _target_distance(index: int) -> float:
	var point: Vector3 = targets[index].position
	var pos := player.position
	if pos.y > 1.15:
		return INF
	if index < 2:
		var prop: Vector3 = room.get_node("Kitchen/Rack" if index == 0 else "Kitchen/Barrel").position
		# Work face is +Z. Side/back and reaching across the counter are invalid.
		if pos.z < prop.z + 0.65 or pos.z > -3.15 or absf(pos.x - prop.x) > 1.15:
			return INF
	elif index < SEAT_START:
		# Both long faces of the counter are work surfaces; ends are not.
		var dz := absf(pos.z - point.z)
		if dz < 0.62 or dz > 1.65 or absf(pos.x - point.x) > 1.15:
			return INF
		return Vector2(pos.x - point.x, dz - 0.65).length()
	elif index == targets.size() - 1:
		if pos.z < 7.0:
			return INF
		var front := _front_queue_model()
		if front != null:
			point = front.position
	else:
		# Seat interaction is radial around the chair, not a single approach marker.
		point = guests[index - SEAT_START].position
	return Vector2(pos.x - point.x, pos.z - point.z).length()

func _find_target() -> void:
	var old := _nearest
	_nearest = -1
	_dropped = -1
	var best := REACH
	for i in targets.size():
		if not _action_available(i):
			continue
		var distance := _target_distance(i)
		if distance <= best:
			best = distance
			_nearest = i
	if old >= 0 and _action_available(old):
		var old_distance := _target_distance(old)
		if old_distance <= REACH and old_distance <= best + SWITCH_MARGIN:
			best = old_distance
			_nearest = old
	if service.items.hand() >= 0 or service.view().escort >= 0:
		return
	for id in item_models:
		var model = item_models[id]
		if model.location != "floor":
			continue
		var distance: float = player.position.distance_to(Vector3(model.position.x, 0, model.position.z))
		if distance < best - (SWITCH_MARGIN if _nearest >= 0 else 0.0):
			best = distance
			_nearest = -1
			_dropped = id

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not _paused and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_rig.look_motion(event.relative)
	elif event.is_action_pressed("pause") and not event.is_echo():
		_paused = not _paused
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _paused else Input.MOUSE_MODE_CAPTURED
		for model in item_models.values():
			if model.location == "floor":
				model.freeze = _paused
		_refresh()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		PhaseManager.start_new_game()
		PhaseManager.go_to_phase(PhaseManager.Phase.TAVERN)
		service.start()
		_paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_refresh()
	elif not _paused and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_Q:
		service.drop()
	elif not _paused and event.is_action_pressed("interact") and not event.is_echo():
		_find_target()
		_interact()

func _update_escort(delta: float) -> void:
	if not escort_model.visible:
		return
	var ground := Vector3(player.position.x, 0, player.position.z)
	if _trail.is_empty() or _trail.back().distance_to(ground) > 0.3:
		_trail.append(ground)
	while _trail.size() > 1 and escort_model.position.distance_to(_trail[0]) < 0.15:
		_trail.pop_front()
	if not _trail.is_empty() and (_trail.size() > 4 or escort_model.position.distance_to(player.position) > 0.9):
		escort_model.position = escort_model.position.move_toward(_trail[0], SPEED * 1.2 * delta)

func _interact() -> void:
	if _dropped >= 0:
		service.pick_dropped(_dropped)
	elif _nearest == targets.size() - 1:
		var front := _front_queue_model()
		if front != null:
			_pickup_origin = front.position
			service.pick_guest()
	elif _nearest == 0:
		service.rack_action()
	elif _nearest == 1:
		service.barrel_action()
	elif _nearest >= 2 and _nearest < SEAT_START:
		service.counter_action(_nearest - 2)
	elif _nearest >= SEAT_START:
		if service.view().escort >= 0 and escort_model.position.distance_to(player.position) > 2.0:
			return
		service.seat_action(_nearest - SEAT_START)

func _hand_position() -> Vector3:
	return player.global_position + player.global_basis * Vector3(0.34, 0.82, -0.30)

func _slot_position(location: String, rack_index: int) -> Vector3:
	if location == "hand":
		return _hand_position()
	if location == "barrel":
		return room.get_node("Kitchen/Barrel").position + Vector3(0, 1.22, 0.53)
	if location == "rack":
		return room.get_node("Kitchen/Rack").position + Vector3(-0.55 + (rack_index % 3) * 0.55, 1.22, -0.24 + floorf(rack_index / 3.0) * 0.48)
	if location.begins_with("counter:"):
		var i := int(location.get_slice(":", 1))
		return Vector3(targets[2 + i].position.x, 1.22, -2.6)
	if location.begins_with("seat:"):
		var i := int(location.get_slice(":", 1))
		var center: Vector3 = room.get_node("Furniture").get_child(i / 2).position
		return center + Vector3(-0.38 if i % 2 == 0 else 0.38, 1.05, 0)
	return Vector3.ZERO

func _sync_items(state: Dictionary) -> void:
	for id in item_models.keys():
		if not state.items.has(id):
			item_models[id].queue_free()
			item_models.erase(id)
	var rack_index := 0
	for id in state.items:
		var item: Dictionary = state.items[id]
		var where: String = item.location
		if not item_models.has(id):
			var model = ITEM.new()
			add_child(model)
			model.setup(id)
			item_models[id] = model
		var model = item_models[id]
		if where == "floor":
			if model.location != "floor":
				model.release(player.global_position + Vector3.UP * 1.05, -player.global_basis.z)
		else:
			var at := _slot_position(where, rack_index)
			if model.location != where or model.position.distance_squared_to(at) > 0.000001:
				model.move_to_slot(where, at, player.rotation.y if where == "hand" else 0.0)
		if where == "rack":
			rack_index += 1
		var ratio := 0.0
		if where == "barrel" and state.pour_left > 0.0:
			ratio = 1.0 - float(state.pour_left) / float(_rules.pour_seconds)
		model.display(item.content, ratio)
	stream.visible = state.pour_left > 0.0

func _prompt(state: Dictionary) -> void:
	if _paused:
		bubble.hide()
		return
	if _dropped >= 0 and item_models.has(_dropped):
		bubble.show_prompt("E", item_models[_dropped].position + Vector3.UP * 0.55)
	elif _nearest < 0 or not _action_available(_nearest):
		bubble.hide()
		return
	else:
		var pos: Vector3 = targets[_nearest].position
		var height := 1.65
		if _nearest == 0:
			pos = room.get_node("Kitchen/Rack").position
			height = 1.7
		elif _nearest == 1:
			pos = room.get_node("Kitchen/Barrel").position
			height = 2.65
		elif _nearest == targets.size() - 1:
			var front := _front_queue_model()
			if front != null:
				pos = front.position
				height = front.body_top + 0.96
		elif _nearest >= SEAT_START:
			pos = guests[_nearest - SEAT_START].position
			height = guests[_nearest - SEAT_START].body_top + 0.96 if state.tables[_nearest - SEAT_START] >= 0 else 1.0
		bubble.show_prompt("E", pos + Vector3.UP * height)
	if bubble.visible:
		var cam: Camera3D = camera_rig.camera
		if cam.is_position_behind(bubble.position):
			bubble.hide()
		else:
			var point := cam.unproject_position(bubble.position)
			var feet := cam.unproject_position(player.position)
			var head := cam.unproject_position(player.position + Vector3.UP * 1.3125)
			var span := absf(feet.y - head.y)
			var rect := Rect2(Vector2(minf(feet.x, head.x) - span * 0.30, minf(feet.y, head.y) - 24), Vector2(absf(feet.x - head.x) + span * 0.60, span + 48))
			if rect.has_point(point):
				bubble.hide()

func _refresh() -> void:
	if service == null or hud == null or bubble == null:
		return
	var state := service.view()
	_sync_queue(state)
	if state.escort != _last_escort:
		_last_escort = state.escort
		escort_model.visible = state.escort >= 0
		_trail.clear()
		if escort_model.visible:
			escort_model.set_size_ratio(_ratio(state, state.escort))
			escort_model.position = _pickup_origin
			escort_model.reset_physics_interpolation()
			_trail.append(Vector3(player.position.x, 0, player.position.z))
	if state.escort >= 0:
		escort_bubble.hide()
	for i in guests.size():
		guests[i].visible = state.tables[i] >= 0
		if guests[i].visible:
			guests[i].set_size_ratio(_ratio(state, state.occupants[i]))
			guest_bubbles[i].position.y = guests[i].body_top + 0.36
			var ratio: float = 1.0 - state.tables[i] / float(_rules.drink_seconds) if state.drinking[i] else state.irritation[state.occupants[i]]
			guest_bubbles[i].update_status("drink" if state.drinking[i] else "order", ratio)
	if _last_items != state.items:
		_sync_items(state)
		_last_items = state.items
	else:
		if state.hand >= 0 and item_models.has(state.hand):
			item_models[state.hand].global_position = _hand_position()
			item_models[state.hand].global_rotation = Vector3(0, player.rotation.y, 0)
		var barrel_id := service.items.at("barrel")
		if barrel_id >= 0 and state.pour_left > 0.0:
			item_models[barrel_id].display("empty", 1.0 - float(state.pour_left) / float(_rules.pour_seconds))
		stream.visible = state.pour_left > 0.0
	var value := "●  %d" % GameState.get_coins()
	if hud.text != value:
		hud.text = value
	pause_label.visible = _paused
	_prompt(state)

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
