extends Node3D
## Preview-only camera; can be replaced by A's player camera at integration.
const FOLLOW_RATE := 32.0
const TURN_RATE := 26.0
const PIVOT_HEIGHT := 1.10
const MIN_PITCH := -0.85
const MAX_PITCH := 0.08
const MOUSE_SENSITIVITY := 0.003

var target: Node3D
var yaw := -PI / 2.0
var pitch := -0.32
var arm: SpringArm3D
var camera: Camera3D
var _socket: Node3D
var _distance := 0.0

func setup(body: Node3D) -> void:
	target = body
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_position = body.global_position + Vector3.UP * PIVOT_HEIGHT
	rotation.y = yaw
	arm = SpringArm3D.new()
	arm.spring_length = 2.75
	arm.margin = 0.10
	arm.collision_mask = 1
	var probe := SphereShape3D.new()
	probe.radius = 0.16
	arm.shape = probe
	arm.rotation.x = pitch
	add_child(arm)
	camera = Camera3D.new()
	camera.fov = 78.0
	camera.near = 0.06
	_socket = Node3D.new()
	arm.add_child(_socket)
	_socket.add_child(camera)
	camera.make_current()

func _process(delta: float) -> void:
	if arm == null:
		return
	# Retract immediately to avoid clipping; extend gradually once clear.
	var safe_distance := arm.get_hit_length()
	_distance = minf(safe_distance, lerpf(_distance, safe_distance, 1.0 - exp(-12.0 * delta)))
	camera.position.z = _distance - safe_distance
	if is_instance_valid(target):
		follow(delta)

func distance_to_player() -> float:
	return _distance

func look_motion(relative: Vector2) -> void:
	yaw = wrapf(yaw - relative.x * MOUSE_SENSITIVITY, -PI, PI)
	pitch = clampf(pitch - relative.y * MOUSE_SENSITIVITY, MIN_PITCH, MAX_PITCH)

func follow(delta: float) -> void:
	if not is_instance_valid(target):
		return
	var pose := target.get_global_transform_interpolated()
	var desired := pose.origin + Vector3.UP * PIVOT_HEIGHT
	# Match horizontal motion exactly; only a small vertical follow lag on jumps.
	global_position.x = desired.x
	global_position.z = desired.z
	global_position.y = lerpf(global_position.y, desired.y, 1.0 - exp(-FOLLOW_RATE * delta))
	rotation.y = pose.basis.get_euler().y
	arm.rotation.x = lerpf(arm.rotation.x, pitch, 1.0 - exp(-TURN_RATE * delta))

func move_direction(input: Vector2) -> Vector3:
	return Basis(Vector3.UP, target.rotation.y if is_instance_valid(target) else yaw) * Vector3(input.x, 0.0, input.y)
