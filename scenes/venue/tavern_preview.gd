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
var _charge := -1.0
var _repair_target := -1
var _repair_held := false
var _tip_labels: Array[Label3D] = []
var _tip_left: Array[float] = []
var _throw_speed := 2.5
var shop: PanelContainer
var shop_buttons: Dictionary = {}
var shop_names := {"table":"Стол + 2 места", "rack":"Полка + 6 кружек", "barrel":"Вторая бочка", "decor":"Декор + Hype"}
var open_button: Button
var coin_models: Dictionary = {}
var extra_rack: Node3D
var extra_barrel: Node3D
var decor: Node3D
var table_colliders: Array[StaticBody3D] = []
var extra_colliders: Array[StaticBody3D] = []
var _shop_near := false
var _last_upgrades: Dictionary = {}
var _shop_marker: Label3D
var charge_meter: ProgressBar
var second_stream: MeshInstance3D
const RECEPTION_POS := Vector3(-2.25,0,8.0)
const MANAGEMENT_POS := Vector3(3.8,0,4.8)
var reception_menu: PanelContainer
var reception_buttons: Array[Button] = []
var _selected_guest := -1
var arrivals: Dictionary = {}
const EXTRA_RACK_POS := Vector3(-5.65, 0, -5.6)
const EXTRA_BARREL_POS := Vector3(2.5, 0, -5.6)


func _ready() -> void:
	get_tree().set_physics_interpolation_enabled(true)
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	PhaseManager.start_new_game()
	PhaseManager.go_to_phase(PhaseManager.Phase.PREP)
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
	service = SERVICE.new(GameState, targets.size() - SEAT_START - 1)
	service.progression = true
	_rules = service.rules()
	for i in range(targets.size() - SEAT_START - 1):
		var guest = PERSON.new()
		add_child(guest)
		guest.position = targets[i + SEAT_START].position - Vector3(0, 0, 1.15)
		guest.rotation.y = -PI / 2.0 if i % 2 == 0 else PI / 2.0
		guest.setup(Color("b49ac7"), true, 1.0, float(_rules.guest_height))
		var tip := Label3D.new()
		tip.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tip.font_size = 48
		tip.modulate = Color("e5b94f")
		tip.outline_size = 5
		guest.add_child(tip)
		tip.hide()
		_tip_labels.append(tip)
		_tip_left.append(0.0)
		guest_bubbles.append(_progress_icon(guest, 1.8))
		guests.append(guest)
	_make_hud()
	for i in int(_rules.queue_capacity):
		var model = PERSON.new()
		add_child(model)
		model.setup(Color("b49ac7"), false, 1.0, float(_rules.guest_height))
		model.position = entrance.position + Vector3(0, 0, i * 0.85)
		model.rotation.y = 0.0
		queue_models.append(model)
		queue_ids.append(-1)
		queue_goals.append(model.position)
		queue_bubbles.append(_progress_icon(model, 2.12))
	escort_model = PERSON.new()
	add_child(escort_model)
	escort_model.setup(Color("b49ac7"), false, 1.0, float(_rules.guest_height))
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
	_make_upgrades()
	_make_shop()
	_make_desks()
	_make_reception_menu()
	service.payment_spawned.connect(_spawn_payment)
	service.tip_awarded.connect(_show_tip)
	service.prepare()

func _desk_distance(pos: Vector3) -> float:
	if player.position.y > 1.15:
		return INF
	return Vector2(player.position.x-pos.x,player.position.z-pos.z).length()

func _desk_reachable(pos: Vector3) -> bool:
	return _desk_distance(pos) <= REACH

func _make_desks() -> void:
	for data in [[RECEPTION_POS,"Регистрация",Color("8e694e")],[MANAGEMENT_POS,"Управление",Color("527e72")]]:
		var desk := Node3D.new()
		room.add_child(desk)
		desk.position = data[0]
		for entry in [[Vector3(0,0.43,0),Vector3(1.35,0.86,0.65),data[2]],[Vector3(0,0.91,0),Vector3(1.49,0.12,0.77),Color("b99267")],[Vector3(0,1.01,0),Vector3(0.40,0.055,0.31),Color("eee1c3")]]:
			var part := MeshInstance3D.new()
			part.mesh = preload("res://scenes/venue/soft_geometry.gd").rounded_box(entry[1],0.07)
			part.position = entry[0]
			part.material_override = preload("res://scenes/venue/tavern_style_meshes.gd").material(entry[2],false)
			desk.add_child(part)
		_box(desk.position+Vector3.UP*0.48,Vector3(1.49,0.96,0.77))
		if data[1] == "Регистрация":
			var label := Label3D.new()
			label.text = data[1]
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.font_size = 38
			label.position.y = 1.9
			desk.add_child(label)

func _make_reception_menu() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	reception_menu = PanelContainer.new()
	layer.add_child(reception_menu)
	reception_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reception_menu.offset_left = -180
	reception_menu.offset_right = 180
	reception_menu.offset_top = -180
	var list := VBoxContainer.new()
	reception_menu.add_child(list)
	var title := Label.new()
	title.text = "Регистрация · выбери место"
	list.add_child(title)
	for i in guests.size():
		var button := Button.new()
		button.pressed.connect(_dispatch_to.bind(i))
		list.add_child(button)
		reception_buttons.append(button)
	var cancel := Button.new()
	cancel.text = "Отмена"
	cancel.pressed.connect(_close_reception)
	list.add_child(cancel)
	reception_menu.hide()

func _open_reception() -> void:
	if not service.can_pick_guest() or not _desk_reachable(RECEPTION_POS):
		return
	_selected_guest = service.view().queue[0]
	reception_menu.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh_reception(service.view())

func _close_reception() -> void:
	if reception_menu.visible:
		reception_menu.hide()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_selected_guest = -1

func _refresh_reception(state: Dictionary) -> void:
	if reception_menu == null or not reception_menu.visible:
		return
	if not service.can_pick_guest() or state.queue.is_empty() or state.queue[0] != _selected_guest:
		_close_reception()
		return
	for i in reception_buttons.size():
		var free := service.seat_available(i)
		reception_buttons[i].text = "Стол %d · место %d%s" % [i/2+1,i%2+1,"" if free else " · недоступно"]
		reception_buttons[i].disabled = not free

func _dispatch_to(seat: int) -> void:
	var state := service.view()
	var id := _selected_guest
	var front := _front_queue_model()
	if front == null or not _desk_reachable(RECEPTION_POS) or id < 0:
		_close_reception()
		return
	var origin: Vector3 = front.position
	if not service.dispatch_guest(seat,id):
		return
	_close_reception()
	var model = PERSON.new()
	add_child(model)
	model.setup(Color("b49ac7"),false,_ratio(state,id),float(_rules.guest_height))
	model.set_variant(id)
	model.set_rich(state.rich.get(id,false))
	model.position = origin
	model.reset_physics_interpolation()
	var approach: Vector3 = targets[SEAT_START+seat].position
	var chair: Vector3 = guests[seat].position
	# Center aisle and table-side approach, avoiding the table footprints.
	arrivals[seat] = {"node":model,"id":id,"path":[Vector3(0,0,approach.z),approach,chair]}

func _walk_model(model: Node3D, goal: Vector3, speed: float, delta: float) -> void:
	var offset := goal-model.position
	var moving := offset.length() > 0.015
	if moving:
		model.rotation.y = lerp_angle(model.rotation.y,atan2(-offset.x,-offset.z),1.0-exp(-14.0*delta))
		model.position = model.position.move_toward(goal,speed*delta)
	model.animate_motion(delta,speed if moving else 0.0)

func _update_arrivals(delta: float) -> void:
	for seat in arrivals.keys():
		var entry: Dictionary = arrivals[seat]
		var model: Node3D = entry.node
		var path: Array = entry.path
		_walk_model(model,path[0],3.0,delta)
		if model.position.distance_to(path[0]) < 0.025:
			path.pop_front()
		if path.is_empty():
			arrivals.erase(seat)
			if not service.arrive_guest(seat,entry.id):
				departures.append({"node":model,"path":[targets[SEAT_START+seat].position,Vector3(0,0,targets[SEAT_START+seat].position.z),Vector3(0,0,7.8),Vector3(-2.5,0,12.8)]})
			else:
				model.queue_free()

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
			queue_models[i].set_rich(state.rich.get(id, false))
			queue_models[i].set_variant(id)
		queue_goals[i] = goal
		queue_models[i].show()
		queue_bubbles[i].position.y = queue_models[i].body_top + 0.36
		queue_bubbles[i].update_status("queue", state.queue_wait[id])

func _update_queue(delta: float) -> void:
	for i in queue_ids.size():
		if queue_ids[i] >= 0:
			_walk_model(queue_models[i], queue_goals[i], float(_rules.queue_move_speed), delta)

func _depart_queue(id: int) -> void:
	var i := queue_ids.find(id)
	if i < 0:
		return
	var model = PERSON.new()
	add_child(model)
	model.setup(Color("b49ac7"), false, queue_models[i].body_top / float(_rules.guest_height), float(_rules.guest_height))
	model.set_rich(queue_models[i]._rich)
	model.set_variant(id)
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
			if not part is MeshInstance3D or part.material_override is ShaderMaterial:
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
	if reception_menu != null:
		_close_reception()
	for entry in arrivals.values():
		entry.node.queue_free()
	arrivals.clear()
	for model in queue_models:
		model.hide()
	_cancel_repair()
	for i in _tip_labels.size():
		_tip_labels[i].hide()
		_tip_left[i] = 0.0
	_charge = -1.0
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

func _depart_guest(seat: int, id: int) -> void:
	_tip_left[seat] = 0.0
	_tip_labels[seat].hide()
	var model = PERSON.new()
	add_child(model)
	model.setup(Color("b49ac7"), false, (guests[seat].body_top - 0.48) / float(_rules.guest_height), float(_rules.guest_height))
	model.set_rich(guests[seat]._rich)
	model.set_variant(id)
	model.position = guests[seat].position
	model.reset_physics_interpolation()
	var approach: Vector3 = targets[SEAT_START + seat].position
	departures.append({"node": model, "path": [approach, Vector3(0, 0, approach.z), Vector3(0, 0, 7.8), Vector3(-2.5, 0, 12.8)]})

func _update_departures(delta: float) -> void:
	for i in range(departures.size() - 1, -1, -1):
		var entry := departures[i]
		var model: Node3D = entry.node
		var path: Array = entry.path
		_walk_model(model, path[0], 3.0, delta)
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

func _box(pos: Vector3, size: Vector3, layer: int = 1) -> StaticBody3D:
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
	return body

func _make_colliders() -> void:
	for wall in room.get_node("Room").get_children():
		_box(wall.position, wall.scale, 8 if wall.name == "Floor" else 1)
	# Exterior platform is walkable through the real doorway.
	_box(Vector3(-6.85, 1.7, 10.5), Vector3(0.3, 3.4, 7))
	_box(Vector3(6.85, 1.7, 10.5), Vector3(0.3, 3.4, 7))
	_box(Vector3(0, 1.7, 13.85), Vector3(14, 3.4, 0.3))
	for table in room.get_node("Furniture").get_children():
		var pos: Vector3 = table.position
		table_colliders.append(_box(pos + Vector3(0, 0.5, 0), Vector3(2.5, 1.0, 1.33)))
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
	if _paused or (shop != null and shop.visible):
		return
	if reception_menu != null and reception_menu.visible:
		_update_queue(delta)
		_update_arrivals(delta)
		_update_departures(delta)
		service.advance(delta)
		return
	if _charge >= 0.0:
		if service.items.hand() < 0:
			_charge = -1.0
		else:
			_charge = minf(float(_rules.throw_charge_seconds), _charge + delta)
	charge_meter.visible = _charge >= 0.0
	charge_meter.value = maxf(0.0, _charge) / float(_rules.throw_charge_seconds)
	_collect_nearby()
	for model in item_models.values():
		if model.location == "floor" and model.position.y < -2.0:
			model.release(Vector3(0, 0.5, 2), Vector3.ZERO, 0.0)
	_shop_near = _desk_reachable(MANAGEMENT_POS)
	if _paused:
		return
	var direction := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move: Vector3 = camera_rig.move_direction(direction)
	if move.length_squared() > 0.001:
		player.rotation.y = lerp_angle(player.rotation.y, atan2(-move.x,-move.z), 1.0-exp(-15.0*delta))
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
	player_model.update_contact_shadow(player.is_on_floor())
	player_model.animate_motion(delta, Vector2(player.get_real_velocity().x,player.get_real_velocity().z).length())
	player_model.visible = camera_rig.distance_to_player() > 0.70
	_update_queue(delta)
	_update_arrivals(delta)
	_update_escort(delta)
	var guest_state := service.view()
	for i in guests.size():
		if guests[i].visible:
			guests[i].animate_motion(delta,0.0,guest_state.drinking[i])
	_update_departures(delta)
	_find_target()
	_update_repair(delta)
	for i in _tip_left.size():
		if _tip_left[i] > 0.0:
			_tip_left[i] = maxf(0.0, _tip_left[i] - delta)
			_tip_labels[i].visible = _tip_left[i] > 0.0
	if service.is_running():
		service.advance(delta)
	else:
		_refresh()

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
		return _desk_distance(RECEPTION_POS)
	else:
		# Seat interaction is radial around the chair, not a single approach marker.
		point = guests[index - SEAT_START].position
	return Vector2(pos.x - point.x, pos.z - point.z).length()

func _find_target() -> void:
	if _repair_held and service.can_repair(_repair_target) and _target_distance(_repair_target + SEAT_START) <= REACH:
		_nearest = _repair_target + SEAT_START
		_dropped = -1
		return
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
	if reception_menu != null and reception_menu.visible:
		if event.is_action_pressed("pause"):
			_close_reception()
		return
	if shop != null and shop.visible:
		if event.is_action_pressed("pause"):
			_toggle_shop(false)
		return
	if event is InputEventMouseMotion and not _paused and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_rig.look_motion(event.relative)
	elif event.is_action_pressed("pause") and not event.is_echo():
		_charge = -1.0
		_cancel_repair()
		_paused = not _paused
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _paused else Input.MOUSE_MODE_CAPTURED
		for model in item_models.values():
			if model.location == "floor":
				model.freeze = _paused
		_refresh()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		PhaseManager.start_new_game()
		PhaseManager.go_to_phase(PhaseManager.Phase.PREP)
		_charge = -1.0
		service.reset_furniture()
		service.upgrades = {"table": 0, "rack": 0, "barrel": 0, "decor": 0}
		service.payments.clear()
		for model in coin_models.values():
			model.queue_free()
		coin_models.clear()
		service.prepare()
		_paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_refresh()
	elif not _paused and event is InputEventKey and not event.echo and event.physical_keycode == KEY_Q:
		if event.pressed and service.items.hand() >= 0:
			_charge = 0.0
		elif not event.pressed and _charge >= 0.0:
			_throw_speed = lerpf(2.5, float(_rules.throw_max_speed), _charge / float(_rules.throw_charge_seconds))
			_charge = -1.0
			service.drop()
			_throw_speed = 2.5
	elif not _paused and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_B:
		if _shop_near and not service.is_running():
			_toggle_shop(true)
	elif not _paused and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F:
		service.request_close()
	elif event.is_action_released("interact"):
		_cancel_repair()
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
	_charge = -1.0
	if not service.is_running() and _desk_reachable(MANAGEMENT_POS):
		_toggle_shop(true)
		return
	if service.is_running() and service.upgrades.barrel > 0 and _extra_distance(EXTRA_BARREL_POS) < 1.5 and service.can_barrel_action(1):
		service.barrel_action(1)
		return
	if service.is_running() and service.upgrades.rack > 0 and _extra_distance(EXTRA_RACK_POS) < 1.5 and service.can_rack_action(1):
		service.rack_action(1)
		return
	if _dropped >= 0:
		service.pick_dropped(_dropped)
	elif _nearest == targets.size() - 1:
		_open_reception()
	elif _nearest == 0:
		service.rack_action()
	elif _nearest == 1:
		service.barrel_action()
	elif _nearest >= 2 and _nearest < SEAT_START:
		service.counter_action(_nearest - 2)
	elif _nearest >= SEAT_START:
		if service.view().escort >= 0 and escort_model.position.distance_to(player.position) > 2.0:
			return
		var seat := _nearest - SEAT_START
		if service.can_repair(seat):
			_repair_target = seat
			_repair_held = true
		else:
			service.seat_action(seat)

func _cancel_repair() -> void:
	_repair_held = false
	_repair_target = -1
	if service != null:
		service.cancel_repair()

func _update_repair(delta: float) -> void:
	if not _repair_held:
		return
	if not service.can_repair(_repair_target) or _nearest != _repair_target + SEAT_START or _target_distance(_nearest) > REACH:
		_cancel_repair()
		return
	if service.hold_repair(_repair_target, delta):
		_cancel_repair()

func _show_tip(seat: int, percent: int) -> void:
	var label := _tip_labels[seat]
	label.text = "+%d%%" % percent
	label.position.y = guests[seat].body_top + 0.95
	label.show()
	_tip_left[seat] = 2.5

func _hand_position() -> Vector3:
	return player.global_position + player.global_basis * Vector3(0.34, 0.48, -0.32)

func _slot_position(location: String, rack_index: int) -> Vector3:
	if location == "hand":
		return _hand_position()
	if location in ["barrel", "barrel2"]:
		return (EXTRA_BARREL_POS if location == "barrel2" else room.get_node("Kitchen/Barrel").position) + Vector3(0, 1.22, 0.53)
	if location in ["rack", "rack2"]:
		var rack_pos: Vector3 = EXTRA_RACK_POS if location == "rack2" else room.get_node("Kitchen/Rack").position
		rack_index %= int(_rules.mug_count)
		return rack_pos + Vector3(-0.55 + (rack_index % 3) * 0.55, 1.22, -0.24 + floorf(rack_index / 3.0) * 0.48)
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
	var rack_indices := {"rack": 0, "rack2": 0}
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
				model.release(_hand_position(), -player.global_basis.z, _throw_speed)
		else:
			var at := _slot_position(where, int(rack_indices.get(where, 0)))
			if model.location != where or model.position.distance_squared_to(at) > 0.000001:
				model.move_to_slot(where, at, player.rotation.y if where == "hand" else 0.0)
		if rack_indices.has(where):
			rack_indices[where] += 1
		var ratio := 0.0
		if where == "barrel2" and state.second_pour > 0.0:
			ratio = 1.0 - float(state.second_pour) / float(_rules.pour_seconds)
		if where == "barrel" and state.pour_left > 0.0:
			ratio = 1.0 - float(state.pour_left) / float(_rules.pour_seconds)
		model.display(item.content, ratio)
	stream.visible = state.pour_left > 0.0

func _prompt(state: Dictionary) -> void:
	bubble.set_progress(0.0)
	if not service.is_running() and _shop_near:
		bubble.show_prompt("E", MANAGEMENT_POS + Vector3.UP*1.6)
		return
	if service.is_running() and service.upgrades.barrel > 0 and _extra_distance(EXTRA_BARREL_POS) < 1.5 and service.can_barrel_action(1):
		bubble.show_prompt("E", EXTRA_BARREL_POS + Vector3.UP * 2.65)
		return
	if service.is_running() and service.upgrades.rack > 0 and _extra_distance(EXTRA_RACK_POS) < 1.5 and service.can_rack_action(1):
		bubble.show_prompt("E", EXTRA_RACK_POS + Vector3.UP * 1.7)
		return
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
			pos = RECEPTION_POS
			height = 1.6
		elif _nearest >= SEAT_START:
			pos = guests[_nearest - SEAT_START].position
			height = guests[_nearest - SEAT_START].body_top + 0.96 if state.tables[_nearest - SEAT_START] >= 0 else 1.0
		bubble.show_prompt("E", pos + Vector3.UP * height)
		bubble.set_progress(service.repair_progress(_repair_target) if _repair_held else 0.0)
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
	if not state.running and PhaseManager.Phase.TAVERN == GameState.get_current_phase():
		PhaseManager.go_to_phase(PhaseManager.Phase.PREP)
	_sync_queue(state)
	_refresh_reception(state)
	if state.escort != _last_escort:
		_last_escort = state.escort
		escort_model.visible = state.escort >= 0
		_trail.clear()
		if escort_model.visible:
			escort_model.set_size_ratio(_ratio(state, state.escort))
			escort_model.set_rich(state.rich.get(state.escort, false))
			escort_model.set_variant(state.escort)
			escort_model.position = _pickup_origin
			escort_model.reset_physics_interpolation()
			_trail.append(Vector3(player.position.x, 0, player.position.z))
	if state.escort >= 0:
		escort_bubble.hide()
	for i in guests.size():
		guests[i].visible = state.tables[i] >= 0
		if guests[i].visible:
			guests[i].set_size_ratio(_ratio(state, state.occupants[i]))
			guests[i].set_rich(state.rich.get(state.occupants[i], false))
			guests[i].set_variant(state.occupants[i])
			guest_bubbles[i].position.y = guests[i].body_top + 0.36
			var ratio: float = 1.0 - state.tables[i] / float(state.drink_duration.get(i, _rules.drink_seconds)) if state.drinking[i] else state.irritation[state.occupants[i]]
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
	var second_id := service.items.at("barrel2")
	if second_id >= 0 and state.second_pour > 0.0:
		item_models[second_id].display("empty", 1.0 - float(state.second_pour) / float(_rules.pour_seconds))
	if second_stream != null:
		second_stream.visible = state.second_pour > 0.0
	_refresh_upgrades()
	var value := "●  %d    Hype %d\n%s" % [GameState.get_coins(), int(GameState.get_hype()), ("Закрытие" if state.closing else "%d с  ·  F закрыть" % ceili(state.shift_left)) if state.running else "Закрыто · E у стойки"]
	if hud.text != value:
		hud.text = value
	pause_label.visible = _paused
	_prompt(state)

func _extra_distance(pos: Vector3) -> float:
	if player.position.z < pos.z + 0.65 or player.position.z > -3.15 or player.position.y > 1.15:
		return INF
	return player.position.distance_to(pos + Vector3(0,0,1.25))

func _make_upgrades() -> void:
	extra_rack = room.get_node("Kitchen/Rack").duplicate()
	room.add_child(extra_rack)
	extra_rack.position = EXTRA_RACK_POS
	extra_barrel = room.get_node("Kitchen/Barrel").duplicate()
	room.add_child(extra_barrel)
	extra_barrel.position = EXTRA_BARREL_POS
	for pos in [EXTRA_RACK_POS, EXTRA_BARREL_POS]:
		extra_colliders.append(_box(pos + Vector3(0,0.55,0), Vector3(1.95,1.1,1.15)))
	second_stream = stream.duplicate()
	add_child(second_stream)
	second_stream.position = EXTRA_BARREL_POS + Vector3(0,1.36,0.53)
	_shop_marker = Label3D.new()
	_shop_marker.text = "Улучшения / открытие"
	_shop_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_shop_marker.font_size = 38
	room.add_child(_shop_marker)
	_shop_marker.position = MANAGEMENT_POS + Vector3.UP*1.9
	decor = Node3D.new()
	room.add_child(decor)
	for x in [-5.8, 5.8]:
		var prop := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.45
		mesh.height = 0.9
		prop.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("76b98c")
		prop.material_override = mat
		decor.add_child(prop)
		prop.position = Vector3(x,0.55,5.7)

func _refresh_upgrades() -> void:
	if extra_rack == null:
		return
	_shop_marker.visible = not service.is_running()
	if _last_upgrades != service.upgrades:
		_last_upgrades = service.upgrades.duplicate()
		_update_equipment()
	if not shop.visible:
		return
	for kind in shop_buttons:
		shop_buttons[kind].disabled = service.is_running() or service.upgrades[kind] > 0 or GameState.get_coins() < int(_rules.upgrade_prices[kind]) + int(_rules.supply_price)
		shop_buttons[kind].text = "Куплено: " + shop_names[kind] if service.upgrades[kind] > 0 else "%s · %d монет" % [shop_names[kind], _rules.upgrade_prices[kind]]

func _update_equipment() -> void:
	room.get_node("Furniture").get_child(2).visible = service.upgrades.table > 0
	table_colliders[2].collision_layer = 1 if service.upgrades.table > 0 else 0
	extra_rack.visible = service.upgrades.rack > 0
	extra_barrel.visible = service.upgrades.barrel > 0
	extra_colliders[0].collision_layer = 1 if extra_rack.visible else 0
	extra_colliders[1].collision_layer = 1 if extra_barrel.visible else 0
	decor.visible = service.upgrades.decor > 0

func _make_shop() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	shop = PanelContainer.new()
	layer.add_child(shop)
	shop.position = Vector2(420, 130)
	shop.custom_minimum_size = Vector2(420, 0)
	var list := VBoxContainer.new()
	shop.add_child(list)
	var title := Label.new()
	title.text = "Подготовка таверны"
	title.add_theme_font_size_override("font_size", 26)
	list.add_child(title)
	for kind in shop_names:
		var button := Button.new()
		button.text = "%s · %d монет" % [shop_names[kind], _rules.upgrade_prices[kind]]
		button.pressed.connect(func(): service.buy_upgrade(kind))
		list.add_child(button)
		shop_buttons[kind] = button
	open_button = Button.new()
	open_button.text = "Открыть таверну"
	open_button.pressed.connect(func(): PhaseManager.go_to_phase(PhaseManager.Phase.TAVERN); service.start(); _toggle_shop(false))
	list.add_child(open_button)
	var close := Button.new()
	close.text = "Назад"
	close.pressed.connect(func(): _toggle_shop(false))
	list.add_child(close)
	shop.hide()
	charge_meter = ProgressBar.new()
	layer.add_child(charge_meter)
	charge_meter.position = Vector2(540, 620)
	charge_meter.size = Vector2(200, 14)
	charge_meter.max_value = 1.0
	charge_meter.show_percentage = false
	charge_meter.hide()

func _toggle_shop(show_shop: bool) -> void:
	shop.visible = show_shop
	_cancel_repair()
	_charge = -1.0
	charge_meter.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if show_shop else Input.MOUSE_MODE_CAPTURED
	_refresh_upgrades()

func _spawn_payment(id: int, seat: int, amount: int) -> void:
	var coin := RigidBody3D.new()
	coin.collision_layer = 4
	coin.collision_mask = 1 | 8
	coin.mass = 0.1
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.22
	mesh.bottom_radius = 0.22
	mesh.height = 0.09
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("efbe52")
	mat.metallic = 0.35
	visual.material_override = mat
	coin.add_child(visual)
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.22
	cylinder.height = 0.09
	shape.shape = cylinder
	coin.add_child(shape)
	var label := Label3D.new()
	label.text = str(amount)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 0.5
	coin.add_child(label)
	add_child(coin)
	coin.position = guests[seat].position + Vector3(0,1.25,0.5)
	coin.linear_velocity = Vector3(0,2.2,2.3)
	coin.angular_velocity = Vector3(3,1,2)
	coin_models[id] = coin

func _collect_nearby() -> void:
	for id in coin_models.keys():
		var coin: RigidBody3D = coin_models[id]
		if coin.position.y < -2.0:
			coin.position = Vector3(0, 0.5, 2)
			coin.linear_velocity = Vector3.ZERO
		if coin.position.distance_to(player.position + Vector3.UP * 0.4) < 0.85:
			if service.collect_payment(id):
				coin.queue_free()
				coin_models.erase(id)

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
