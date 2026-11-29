extends Node3D
## Abstract stand-in for a player or a seated guest. No character art.

func setup(color: Color, seated: bool = false) -> void:
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.26
	capsule.height = 0.92 if seated else 1.75
	capsule.radial_segments = 32
	capsule.rings = 12
	body.mesh = capsule
	body.position.y = capsule.height * 0.5 + (0.48 if seated else 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	body.material_override = material
	add_child(body)
