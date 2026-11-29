extends Node3D
## Abstract stand-in. Size affects only body geometry, not attached UI.
var _body: MeshInstance3D
var _seated := false
var body_top := 1.75

func setup(color: Color, seated: bool = false, ratio: float = 1.0) -> void:
	_seated = seated
	_body = MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radial_segments = 24
	capsule.rings = 10
	_body.mesh = capsule
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	_body.material_override = material
	add_child(_body)
	set_size_ratio(ratio)

func set_size_ratio(ratio: float) -> void:
	var capsule: CapsuleMesh = _body.mesh
	capsule.radius = 0.26 * ratio
	capsule.height = (0.92 if _seated else 1.75) * ratio
	var base := 0.48 if _seated else 0.0
	_body.position.y = base + capsule.height * 0.5
	body_top = base + capsule.height
