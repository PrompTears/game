extends Node3D
## Temporary B-side controller for testing the tavern without A's player scene.
const ROOM = preload("res://scenes/venue/TavernRoom.tscn")
const SERVICE = preload("res://scripts/systems/tavern_service.gd")
const FOLLOW_CAMERA = preload("res://scenes/venue/tavern_follow_camera.gd")
const PERSON = preload("res://scenes/venue/tavern_person.gd")
const SPEED := 4.8
const REACH := 1.25
const RADIUS := 0.26
var service: TavernService
var room: Node3D
var player: CharacterBody3D
var player_model: Node3D
var camera_rig: Node3D
var targets: Array[Node3D] = []
var guests: Array[Node3D] = []
var guest_labels: Array[Label3D] = []
var queue_models: Array[Node3D] = []
var escort_model: Node3D
var entrance: Node3D
var _last_escort := -1
var _trail: Array[Vector3] = []
var hud: Label
var hint: Label
var mug: MeshInstance3D
var counter_mug: MeshInstance3D
var _message := "Возьми первого гостя у входа."
var _nearest := -1
var _paused := false
var _rules: Dictionary

func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	PhaseManager.start_new_game()
	PhaseManager.go_to_phase(PhaseManager.Phase.TAVERN)
	room = ROOM.instantiate()
	add_child(room)
	for path in ["Stations/Supply", "Stations/Stove", "Stations/Pass"]:
		targets.append(room.get_node(path))
	for seat in room.get_node("Tables").get_children():
		targets.append(seat)
	entrance = room.get_node("Entrance")
	targets.append(entrance)
	_make_colliders()
	_make_player()
	counter_mug = _make_mug()
	room.get_node("Kitchen/Pass").add_child(counter_mug)
	counter_mug.position = Vector3(0, 1.15, 0)
	camera_rig = FOLLOW_CAMERA.new()
	add_child(camera_rig)
	camera_rig.yaw = PI
	camera_rig.setup(player)
	player.rotation.y = camera_rig.yaw
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in range(targets.size() - 4):
		var guest := Node3D.new()
		add_child(guest)
		guest.position = targets[i + 3].position - Vector3(0, 0, 1.15)
		var person = PERSON.new()
		guest.add_child(person)
		person.setup(Color("b49ac7"), true)
		person.rotation.y = -PI / 2.0
		var label := Label3D.new()
		label.position.y = 1.8
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 34
		label.outline_size = 8
		guest.add_child(label)
		guests.append(guest)
		guest_labels.append(label)
	_make_hud()
	service = SERVICE.new(GameState, guests.size())
	_rules = service.rules()
	for i in int(_rules.queue_capacity):
		var model = PERSON.new()
		add_child(model)
		model.setup(Color("b49ac7"))
		model.position = entrance.position + Vector3(i * 0.85, 0, 0)
		queue_models.append(model)
	escort_model = PERSON.new()
	add_child(escort_model)
	escort_model.setup(Color("b49ac7"))
	escort_model.visible = false
	service.changed.connect(_refresh)
	EventBus.resources_changed.connect(_refresh)
	EventBus.hype_changed.connect(func(_value: float): _refresh())
	service.start()

func _make_player() -> void:
	player = CharacterBody3D.new()
	player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	player.collision_layer = 2
	player.collision_mask = 1
	add_child(player)
	player.position = Vector3(0, 0, 6.3)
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
	mug = _make_mug()
	mug.position = Vector3(0.39, 0.94, -0.18)
	player_model.add_child(mug)

func _make_mug() -> MeshInstance3D:
	var cup := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.12
	cylinder.bottom_radius = 0.12
	cylinder.height = 0.22
	cup.mesh = cylinder
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("e5aa48")
	cup.material_override = mat
	var foam := MeshInstance3D.new()
	var top := CylinderMesh.new()
	top.top_radius = 0.12
	top.bottom_radius = 0.12
	top.height = 0.035
	foam.mesh = top
	foam.position.y = 0.115
	var cream := StandardMaterial3D.new()
	cream.albedo_color = Color("f2dfb0")
	foam.material_override = cream
	cup.add_child(foam)
	return cup

func _box(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	add_child(body)
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)

func _make_colliders() -> void:
	for wall in room.get_node("Room").get_children():
		if wall.name != "Floor":
			_box(wall.position, wall.scale)
	# Invisible boundary at the entrance: the prototype has no exterior yet.
	_box(Vector3(0, 1.7, 9.95), Vector3(2.6, 3.4, 0.1))
	for table in room.get_node("Furniture").get_children():
		var pos: Vector3 = table.position
		_box(pos + Vector3(0, 0.5, 0), Vector3(2.5, 1.0, 1.33))
	for path in ["Kitchen/Supply", "Kitchen/Stove", "Kitchen/Pass"]:
		var pos: Vector3 = room.get_node(path).position
		_box(pos + Vector3(0, 0.55, 0), Vector3(1.85, 1.1, 1.05))

func _make_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	layer.add_child(panel)
	panel.offset_left = 16
	panel.offset_top = 16
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.18, 0.22, 0.21, 0.94)
	style.border_color = Color("b9a587")
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)
	var title := Label.new()
	title.text = "ТРАКТИР  /  ПИВО"
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color("f3d5a2"))
	box.add_child(title)
	hud = Label.new()
	hud.add_theme_font_size_override("font_size", 15)
	box.add_child(hud)
	var prompt := PanelContainer.new()
	layer.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.offset_left = -250
	prompt.offset_right = 250
	prompt.offset_top = -96
	prompt.offset_bottom = -48
	prompt.add_theme_stylebox_override("panel", style)
	hint = Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.add_child(hint)
	var help := Label.new()
	layer.add_child(help)
	help.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	help.offset_left = -340
	help.offset_right = 340
	help.offset_top = -36
	help.offset_bottom = -12
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_constant_override("outline_size", 5)
	help.text = "WASD — движение   •   Мышь — обзор   •   E — действие   •   Esc — пауза   •   R — сброс"

func _physics_process(delta: float) -> void:
	if _paused:
		return
	var direction := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	player.velocity = camera_rig.move_direction(direction) * SPEED
	player.rotation.y = camera_rig.rotation.y
	player.move_and_slide()
	camera_rig.follow(delta)
	player.rotation.y = camera_rig.rotation.y
	player_model.visible = camera_rig.distance_to_player() > 0.70
	_nearest = -1
	var best := REACH
	for i in targets.size():
		var distance := player.position.distance_to(targets[i].position)
		if distance <= best:
			best = distance
			_nearest = i
	_update_escort(delta)
	service.advance(delta)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not _paused and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_rig.look_motion(event.relative)
	elif event.is_action_pressed("pause") and not event.is_echo():
		_paused = not _paused
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _paused else Input.MOUSE_MODE_CAPTURED
		_refresh()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		PhaseManager.start_new_game()
		PhaseManager.go_to_phase(PhaseManager.Phase.TAVERN)
		service.start()
		_paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_message = "Новая смена."
		_refresh()
	elif not _paused and event.is_action_pressed("interact") and not event.is_echo():
		_interact()

func _update_escort(delta: float) -> void:
	if not escort_model.visible:
		return
	# Follow the player's actual route rather than cutting across furniture.
	if _trail.is_empty() or _trail.back().distance_to(player.position) > 0.3:
		_trail.append(player.position)
	while _trail.size() > 1 and escort_model.position.distance_to(_trail[0]) < 0.15:
		_trail.pop_front()
	if not _trail.is_empty() and (_trail.size() > 4 or escort_model.position.distance_to(player.position) > 0.9):
		escort_model.position = escort_model.position.move_toward(_trail[0], SPEED * 1.2 * delta)

func _interact() -> void:
	if _nearest == targets.size() - 1:
		_message = "Гость следует за тобой." if service.pick_guest() else "Нет свободных мест, гостей или руки заняты."
		_refresh()
		return
	if _nearest >= 3 and service.view().escort >= 0:
		if escort_model.position.distance_to(player.position) > 2.0:
			_message = "Подожди гостя."
		else:
			_message = "Гость сел." if service.seat_guest(_nearest - 3) else "Место занято."
		_refresh()
		return
	match _nearest:
		0: _message = "Пиво закуплено." if service.buy() else "Не хватает денег или склад заполнен."
		1: _message = "Начат розлив." if service.pour() else "Нет запаса или кружка уже занята."
		2: _message = "Кружка в руках." if service.take() else "Нет готовой кружки."
		-1: _message = "Подойди ближе к станции или столу."
		_: _message = "Гость обслужен." if service.serve(_nearest - 3) else "Нужна кружка и ожидающий гость."
	_refresh()

func _refresh() -> void:
	if service == null or hud == null:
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
			_trail.append(player.position)
	for i in guests.size():
		var patience: float = state.tables[i]
		guests[i].visible = patience >= 0
		guest_labels[i].text = "Пиво • %d с" % ceili(patience)
		guest_labels[i].modulate = Color("f0b45e") if patience < 10 else Color.WHITE
	mug.visible = state.carrying
	counter_mug.visible = state.beer_ready
	var station := "Свободен"
	if state.carrying:
		station = "Кружка в руках"
	elif state.beer_ready:
		station = "Готово — забери на выдаче"
	elif state.pour_left > 0:
		station = "Розлив: %.1f с" % state.pour_left
	hud.text = "Монеты: %d  •  Запас: %d\nHype: %.0f / 100\nОчередь: %d  •  Места: %d/%d\nПродано: %d  •  Ушло: %d\n%s\nЗакупка: %d / продажа: %d" % [GameState.get_coins(), GameState.get_ingredients().get(_rules.ingredient_id, 0), GameState.get_hype(), state.queue.size(), guests.size() - state.tables.count(-1.0), guests.size(), state.served, state.lost, station, _rules.supply_price, _rules.beer_price]
	var action := "Подойди к входу или станции"
	if _nearest == targets.size() - 1:
		action = "E — Взять первого гостя"
	elif _nearest >= 3:
		var seat := _nearest - 3
		action = "E — Посадить гостя" if state.escort >= 0 else "E — Подать пиво"
		if state.escort >= 0 and state.tables[seat] >= 0:
			action = "Место занято"
	elif _nearest >= 0:
		action = ["E — Купить пиво", "E — Налить кружку", "E — Забрать кружку"][_nearest]
	hint.text = ("ПАУЗА" if _paused else action) + "\n" + _message

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
