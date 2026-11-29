extends Node3D
## Independent B-side preview. Shared player integration comes later.
const ROOM = preload("res://scenes/venue/TavernRoom.tscn")
const SERVICE = preload("res://scripts/systems/tavern_service.gd")
const FOLLOW_CAMERA = preload("res://scenes/venue/tavern_follow_camera.gd")
const PERSON = preload("res://scenes/venue/tavern_person.gd")
const ITEM = preload("res://scenes/venue/tavern_item.gd")
const BUBBLE = preload("res://scenes/venue/tavern_bubble.gd")
const BEER_ICON = preload("res://scenes/venue/icons/beer.svg")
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

func _ready() -> void:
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
	_make_colliders()
	_make_player()
	camera_rig = FOLLOW_CAMERA.new()
	add_child(camera_rig)
	camera_rig.yaw = PI
	camera_rig.setup(player)
	player.rotation.y = camera_rig.yaw
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in range(targets.size() - SEAT_START - 1):
		var guest = PERSON.new()
		add_child(guest)
		guest.position = targets[i + SEAT_START].position - Vector3(0, 0, 1.15)
		guest.setup(Color("b49ac7"), true)
		_order_icon(guest, 1.75)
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
	escort_model = PERSON.new()
	add_child(escort_model)
	escort_model.setup(Color("b49ac7"))
	escort_model.visible = false
	bubble = BUBBLE.new()
	add_child(bubble)
	_make_stream()
	service.changed.connect(_refresh)
	EventBus.resources_changed.connect(_refresh)
	EventBus.hype_changed.connect(func(_value: float): _refresh())
	service.start()

func _order_icon(parent: Node3D, height: float) -> void:
	var icon := Sprite3D.new()
	icon.texture = BEER_ICON
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.pixel_size = 0.0045
	icon.position.y = height
	parent.add_child(icon)

func _make_player() -> void:
	player = CharacterBody3D.new()
	player.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	player.collision_layer = 2
	player.collision_mask = 1 | 8
	add_child(player)
	player.position = Vector3(0, 0, 4.8)
	var collision := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = 1.75
	collision.shape = shape
	collision.position.y = 0.875
	player.add_child(collision)
	player_model = PERSON.new()
	player.add_child(player_model)
	player_model.setup(Color("4d9e9b"))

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
	var velocity: Vector3 = camera_rig.move_direction(direction) * SPEED
	player.velocity.x = velocity.x
	player.velocity.z = velocity.z
	if player.is_on_floor():
		if Input.is_action_just_pressed("jump"):
			player.velocity.y = 5.2
		else:
			player.velocity.y = -0.1
	else:
		player.velocity.y -= 16.0 * delta
	player.rotation.y = camera_rig.rotation.y
	player.move_and_slide()
	camera_rig.follow(delta)
	player.rotation.y = camera_rig.rotation.y
	player_model.visible = camera_rig.distance_to_player() > 0.70
	_update_escort(delta)
	_find_target()
	service.advance(delta)

func _find_target() -> void:
	_nearest = -1
	_dropped = -1
	var best := REACH
	for i in targets.size():
		var distance := Vector2(player.position.x - targets[i].position.x, player.position.z - targets[i].position.z).length()
		if i >= 2 and i < SEAT_START:
			distance = Vector2(player.position.x - targets[i].position.x, maxf(0.0, absf(player.position.z - targets[i].position.z) - 0.65)).length()
		if distance <= best:
			best = distance
			_nearest = i
	if service.items.hand() >= 0 or service.view().escort >= 0:
		return
	for id in item_models:
		var model = item_models[id]
		if model.location != "floor":
			continue
		var distance: float = player.position.distance_to(Vector3(model.position.x, 0, model.position.z))
		if distance <= best:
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
	return player.global_position + player.global_basis * Vector3(0.42, 1.05, -0.32)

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
		return
	if _nearest < 0:
		bubble.hide()
		return
	var hand: int = state.hand
	var content: String = service.items.item(hand).get("content", "")
	var action := ""
	var height := 1.8
	var pos: Vector3 = targets[_nearest].position
	if _nearest == targets.size() - 1:
		height = 2.2
		if state.escort < 0 and hand < 0 and not state.queue.is_empty() and service._has_free_seat():
			action = "E  ·  Взять гостя"
	elif _nearest == 0:
		if hand < 0:
			action = "E  ·  Взять кружку" if service.items.at("rack") >= 0 else "Нет кружек"
		elif content in ["empty", "dirty"]:
			action = "E  ·  Вернуть кружку"
	elif _nearest == 1:
		if state.pour_left > 0:
			action = "Розлив  ·  %.1f с" % state.pour_left
		elif service.items.at("barrel") >= 0 and hand < 0:
			action = "E  ·  Забрать пиво"
		elif content == "empty" and service.items.at("barrel") < 0 and GameState.get_coins() >= int(_rules.supply_price):
			action = "E  ·  Налить (%d мон.)" % _rules.supply_price
		height = 2.45
	elif _nearest < SEAT_START:
		var occupied := service.items.at("counter:%d" % (_nearest - 2)) >= 0
		if occupied and hand < 0:
			action = "E  ·  Забрать"
		elif not occupied and hand >= 0:
			action = "E  ·  Поставить"
	elif _nearest >= SEAT_START:
		var seat := _nearest - SEAT_START
		if state.escort >= 0 and state.tables[seat] < 0 and service.items.at("seat:%d" % seat) < 0:
			action = "E  ·  Посадить" if escort_model.position.distance_to(player.position) <= 2.0 else "Подожди гостя"
		elif state.escort < 0 and hand < 0 and service.items.at("seat:%d" % seat) >= 0:
			action = "E  ·  Убрать кружку"
		elif content == "beer" and state.tables[seat] > 0 and service.items.at("seat:%d" % seat) < 0:
			action = "E  ·  Подать пиво"
		height = 1.05
	# Pin to physical prop instead of the player's reach marker.
	if _nearest == 0:
		pos = room.get_node("Kitchen/Rack").position
		height = 1.7
	elif _nearest == 1:
		pos = room.get_node("Kitchen/Barrel").position
		height = 2.65
	elif _nearest < SEAT_START:
		height = 1.65
	elif _nearest != targets.size() - 1:
		pos = guests[_nearest - SEAT_START].position
		height = 2.25 if state.tables[_nearest - SEAT_START] >= 0 else 0.95
	bubble.show_prompt("E" if action.begins_with("E") else "", pos + Vector3.UP * height)
	if bubble.visible:
		# Do not draw a prompt over the player's capsule, even if the anchor is behind it.
		var cam: Camera3D = camera_rig.camera
		if cam.is_position_behind(bubble.position):
			bubble.hide()
		else:
			var point := cam.unproject_position(bubble.position)
			var feet := cam.unproject_position(player.position)
			var head := cam.unproject_position(player.position + Vector3.UP * 1.75)
			var span := absf(feet.y - head.y)
			var rect := Rect2(Vector2(minf(feet.x, head.x) - span * 0.30, minf(feet.y, head.y) - 24), Vector2(absf(feet.x - head.x) + span * 0.60, span + 48))
			if rect.has_point(point):
				bubble.hide()

func _refresh() -> void:
	if service == null or hud == null or bubble == null:
		return
	var state := service.view()
	for i in queue_models.size():
		queue_models[i].visible = i < state.queue.size()
	if state.escort != _last_escort:
		_last_escort = state.escort
		escort_model.visible = state.escort >= 0
		_trail.clear()
		if escort_model.visible:
			escort_model.position = entrance.position
			_trail.append(Vector3(player.position.x, 0, player.position.z))
	for i in guests.size():
		guests[i].visible = state.tables[i] >= 0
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
