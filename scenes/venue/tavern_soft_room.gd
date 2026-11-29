extends Node3D
## Visual-only conversion of the blockout. Existing station transforms and colliders stay intact.
const SOFT = preload("res://scenes/venue/soft_geometry.gd")

func _ready() -> void:
	_soften(self)

func _soften(node: Node) -> void:
	if node is MeshInstance3D:
		var part := node as MeshInstance3D
		if part.mesh is BoxMesh:
			var path := str(get_path_to(part))
			if not path.begins_with("Room/Floorboards/") and not path.begins_with("Room/Ceiling/"):
				var size: Vector3 = part.mesh.size * part.scale.abs()
				if size.x > 0.005 and size.y > 0.005 and size.z > 0.005:
					part.mesh = SOFT.rounded_box(size, minf(0.095, size.length() * 0.10))
					part.scale = Vector3.ONE
	for child in node.get_children():
		_soften(child)
