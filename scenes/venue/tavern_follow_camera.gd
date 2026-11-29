extends Node3D
## Preview-only camera; can be replaced by A's player camera at integration.
const FOLLOW_RATE := 15.0
const TURN_RATE := 18.0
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
	global_position = body.global_position + Vector3.UP * 1.45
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

func distance_to_player() -> float:
	return _distance

func look_motion(relative: Vector2) -> void:
	yaw = wrapf(yaw - relative.x * MOUSE_SENSITIVITY, -PI, PI)
	pitch = clampf(pitch - relative.y * MOUSE_SENSITIVITY, MIN_PITCH, MAX_PITCH)

func follow(delta: float) -> void:
	if not is_instance_valid(target):
		return
	global_position = global_position.lerp(target.global_position + Vector3.UP * 1.45, 1.0 - exp(-FOLLOW_RATE * delta))
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-TURN_RATE * delta))
	arm.rotation.x = lerpf(arm.rotation.x, pitch, 1.0 - exp(-TURN_RATE * delta))

func move_direction(input: Vector2) -> Vector3:
	return Basis(Vector3.UP, rotation.y) * Vector3(input.x, 0.0, input.y)
