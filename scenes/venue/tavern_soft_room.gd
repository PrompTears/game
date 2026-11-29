extends Node3D
## Round the functional props only. Walls and floor stay flat.
const SOFT = preload("res://scenes/venue/soft_geometry.gd")

func _ready() -> void:
	for group in [$Furniture, $Kitchen]:
		_soften(group)

func _soften(node: Node) -> void:
	if node is MeshInstance3D and node.mesh is BoxMesh:
		var size: Vector3 = node.mesh.size * node.scale.abs()
		node.mesh = SOFT.rounded_box(size, 0.12)
		node.scale = Vector3.ONE
	for child in node.get_children():
		_soften(child)
