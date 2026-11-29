extends Node3D
## Room style swaps visual resources only. Keep original node paths and transforms.
const SHADOW = preload("res://scenes/venue/tavern_contact_shadow.gd")
const SOFT = preload("res://scenes/venue/soft_geometry.gd")

func _ready() -> void:
	for group in [$Furniture, $Kitchen]:
		_soften(group)
	for table in $Furniture.get_children():
		_add_contact(table, Vector2(2.85, 1.85))
	for prop in $Kitchen.get_children():
		_add_contact(prop, Vector2(8.5, 1.65) if prop.name == "Counter" else Vector2(2.35, 1.65))

func _add_contact(parent: Node3D, size: Vector2) -> void:
	var shadow = SHADOW.new()
	parent.add_child(shadow)
	shadow.setup(size, 0.85)

func _soften(node: Node) -> void:
	if node is MeshInstance3D and node.mesh is BoxMesh:
		var size: Vector3 = node.mesh.size * node.scale.abs()
		node.mesh = SOFT.rounded_box(size, 0.12)
		node.scale = Vector3.ONE
	for child in node.get_children():
		_soften(child)
