extends RigidBody3D
## Physical view of an item. The service owns its identity and location.
var item_id := -1
var location := ""
var liquid: MeshInstance3D
var foam: MeshInstance3D
var shell: MeshInstance3D
var _last_content := ""
var _last_fill := -1.0

func setup(id: int) -> void:
	item_id = id
	collision_layer = 4
	collision_mask = 1 | 4 | 8
	mass = 0.2
	continuous_cd = true
	freeze = true
	var shape := CylinderShape3D.new()
	shape.radius = 0.15
	shape.height = 0.28
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)
	# Open cup with a thick rim, using a simple torus and a hollow cylinder.
	shell = _cylinder(0.145, 0.26, Color("d7e1dc"), 0)
	var rim := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.115
	ring.outer_radius = 0.15
	rim.mesh = ring
	rim.position.y = 0.13
	rim.material_override = shell.material_override
	add_child(rim)
	var inside := _cylinder(0.112, 0.025, Color("657a79"), -0.115)
	inside.name = "Inside"
	liquid = _cylinder(0.112, 0.23, Color("d9a44f"), 0)
	foam = _cylinder(0.113, 0.035, Color("fff0cc"), 0.13)
	liquid.hide()
	foam.hide()

func _cylinder(radius: float, height: float, color: Color, y: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.cap_top = color != Color("d7e1dc")
	mesh.radial_segments = 32
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	node.material_override = mat
	node.position.y = y
	add_child(node)
	return node

func display(content: String, fill: float = 0.0) -> void:
	var ratio := 1.0 if content == "beer" else clampf(fill, 0, 1)
	if _last_content == content and is_equal_approx(_last_fill, ratio):
		return
	_last_content = content
	_last_fill = ratio
	liquid.visible = ratio > 0
	foam.visible = ratio > 0
	liquid.scale.y = maxf(0.01, ratio)
	liquid.position.y = -0.115 + ratio * 0.115
	foam.position.y = -0.115 + ratio * 0.245
	# Keep the fill visible above the rim once ready.
	shell.material_override.albedo_color = Color("a6a29a") if content == "dirty" else Color("d7e1dc")

func move_to_slot(where: String, at: Vector3, yaw: float = 0.0) -> void:
	location = where
	freeze = true
	collision_layer = 0
	collision_mask = 0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_position = at
	global_rotation = Vector3(0, yaw, 0)

func release(at: Vector3, direction: Vector3, speed: float = 2.5) -> void:
	location = "floor"
	global_position = at
	collision_layer = 4
	collision_mask = 1 | 4 | 8
	freeze = false
	sleeping = false
	linear_velocity = direction * speed + Vector3.UP * 1.5
	angular_velocity = Vector3(2.8, 1.2, -2.0)
