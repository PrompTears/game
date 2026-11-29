extends Node3D
## Simple low-poly human used only by the tavern preview.
var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var clock := 0.0

func setup(coat: Color, apron: bool, seated: bool = false) -> void:
	var skin := Color("d5a17a")
	var leather := Color("513627")
	var pants := Color("3c4548")
	var shirt := Color("e1c9a7")
	var hip := 0.80 if not seated else 0.49
	_box(self, Vector3(0, hip + 0.29, 0), Vector3(0.46, 0.57, 0.29), coat)
	_box(self, Vector3(0, hip + 0.04, 0), Vector3(0.47, 0.10, 0.30), leather)
	if apron:
		_box(self, Vector3(0, hip + 0.14, -0.16), Vector3(0.33, 0.70, 0.035), shirt)
		_box(self, Vector3(0, hip + 0.27, 0.16), Vector3(0.10, 0.08, 0.035), shirt)
	_box(self, Vector3(0, hip + 0.64, 0), Vector3(0.15, 0.14, 0.16), skin)
	_box(self, Vector3(0, hip + 0.79, 0), Vector3(0.31, 0.32, 0.29), skin)
	_box(self, Vector3(0, hip + 0.94, 0.025), Vector3(0.34, 0.13, 0.34), leather)
	_box(self, Vector3(0, hip + 0.82, 0.13), Vector3(0.33, 0.18, 0.08), leather)
	_box(self, Vector3(0, hip + 0.75, -0.16), Vector3(0.075, 0.08, 0.055), skin.darkened(0.1))
	for side in [-1, 1]:
		_box(self, Vector3(side * 0.073, hip + 0.82, -0.148), Vector3(0.032, 0.025, 0.014), Color("34291f"))
		var arm := Node3D.new()
		add_child(arm)
		arm.position = Vector3(side * 0.31, hip + 0.48, 0)
		_box(arm, Vector3(0, -0.15, 0), Vector3(0.17, 0.31, 0.18), coat)
		_box(arm, Vector3(0, -0.34, 0), Vector3(0.13, 0.15, 0.15), shirt)
		_box(arm, Vector3(0, -0.46, 0), Vector3(0.14, 0.13, 0.14), skin)
		if seated:
			arm.rotation.x = -0.6
		arms.append(arm)
		var leg := Node3D.new()
		add_child(leg)
		leg.position = Vector3(side * 0.13, hip, 0)
		if seated:
			_box(leg, Vector3(0, -0.04, -0.19), Vector3(0.20, 0.21, 0.42), pants)
			_box(leg, Vector3(0, -0.25, -0.33), Vector3(0.17, 0.37, 0.18), pants)
			_box(leg, Vector3(0, -0.43, -0.38), Vector3(0.20, 0.12, 0.28), leather)
		else:
			_box(leg, Vector3(0, -0.29, 0), Vector3(0.21, 0.58, 0.21), pants)
			_box(leg, Vector3(0, -0.61, -0.03), Vector3(0.22, 0.31, 0.24), leather)
			_box(leg, Vector3(0, -0.74, -0.10), Vector3(0.23, 0.12, 0.36), leather)
		legs.append(leg)

func walk(delta: float, moving: bool, carrying: bool) -> void:
	if moving:
		clock += delta * 11.0
	var wave := sin(clock) * 0.45 if moving else 0.0
	for i in legs.size():
		var swing := wave * (1.0 if i == 0 else -1.0)
		legs[i].rotation.x = lerpf(legs[i].rotation.x, swing, 1.0 - exp(-14.0 * delta))
		var arm_swing := -0.75 if carrying and i == 1 else -swing * 0.7
		arms[i].rotation.x = lerpf(arms[i].rotation.x, arm_swing, 1.0 - exp(-14.0 * delta))

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	part.material_override = material
	part.position = pos
	parent.add_child(part)
