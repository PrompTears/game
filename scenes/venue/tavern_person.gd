extends Node3D
## Rounded, stylized human used by the independent tavern preview.
const SOFT = preload("res://scenes/venue/soft_geometry.gd")
var legs: Array[Node3D] = []
var arms: Array[Node3D] = []
var clock := 0.0

func setup(coat: Color, apron: bool, seated: bool = false) -> void:
	var skin := Color("e0ae8e")
	var hair := Color("765044") if apron else coat.darkened(0.52)
	var leather := Color("765348")
	var pants := Color("59646d")
	var shirt := Color("f0dfc5")
	var hip := 0.75 if not seated else 0.49
	_round(self, Vector3(0, hip + 0.27, 0), Vector3(0.48, 0.58, 0.34), coat, 0.16)
	_round(self, Vector3(0, hip + 0.055, 0), Vector3(0.49, 0.095, 0.34), leather, 0.035)
	_round(self, Vector3(0, hip + 0.057, -0.174), Vector3(0.10, 0.075, 0.035), Color("e2b76c"), 0.015)
	if apron:
		_round(self, Vector3(0, hip + 0.27, -0.175), Vector3(0.32, 0.38, 0.06), shirt, 0.029)
		_round(self, Vector3(0, hip - 0.10, -0.18), Vector3(0.39, 0.37, 0.06), shirt, 0.028)
		for side in [-1, 1]:
			var strap := _round(self, Vector3(side * 0.11, hip + 0.32, 0.167), Vector3(0.055, 0.42, 0.04), shirt, 0.019)
			strap.rotation.z = side * 0.23
		_round(self, Vector3(0, hip + 0.07, 0.181), Vector3(0.37, 0.065, 0.05), shirt, 0.025)
	_ball(self, Vector3(0, hip + 0.59, 0), Vector3(0.16, 0.20, 0.17), skin)
	var head := Vector3(0, hip + 0.83, 0)
	_ball(self, head, Vector3(0.44, 0.46, 0.41), skin)
	_ball(self, head + Vector3(0, 0.12, 0.055), Vector3(0.46, 0.30, 0.41), hair)
	_ball(self, head + Vector3(0, 0.02, 0.14), Vector3(0.42, 0.38, 0.20), hair)
	var tuft := _ball(self, head + Vector3(-0.08, 0.19, -0.06), Vector3(0.27, 0.16, 0.29), hair.lightened(0.07))
	tuft.rotation.z = -0.28
	for side in [-1, 1]:
		_ball(self, head + Vector3(side * 0.22, -0.02, 0), Vector3(0.10, 0.13, 0.10), skin)
		_ball(self, head + Vector3(side * 0.095, 0.022, -0.186), Vector3(0.081, 0.088, 0.035), Color("fff1dc"))
		_ball(self, head + Vector3(side * 0.095, 0.018, -0.205), Vector3(0.045, 0.056, 0.021), Color("4c3d43"))
		_ball(self, head + Vector3(side * 0.086, 0.031, -0.215), Vector3(0.014, 0.015, 0.009), Color.WHITE)
		_ball(self, head + Vector3(side * 0.14, -0.065, -0.152), Vector3(0.075, 0.044, 0.025), Color("d99a85"))
		var brow := _round(self, head + Vector3(side * 0.095, 0.083, -0.175), Vector3(0.085, 0.025, 0.025), hair, 0.012)
		brow.rotation.z = side * -0.08
	_ball(self, head + Vector3(0, -0.037, -0.21), Vector3(0.082, 0.075, 0.095), skin.lightened(0.035))
	_round(self, head + Vector3(0, -0.113, -0.173), Vector3(0.089, 0.024, 0.027), Color("a86d65"), 0.012)
	for side in [-1, 1]:
		var arm := Node3D.new()
		add_child(arm)
		arm.position = Vector3(side * 0.29, hip + 0.45, 0)
		_round(arm, Vector3(0, -0.12, 0), Vector3(0.21, 0.32, 0.22), coat, 0.10)
		_round(arm, Vector3(0, -0.31, 0), Vector3(0.155, 0.18, 0.17), shirt, 0.07)
		_ball(arm, Vector3(0, -0.43, 0), Vector3(0.17, 0.18, 0.16), skin)
		if seated:
			arm.rotation.x = -0.75
		arms.append(arm)
		var leg := Node3D.new()
		add_child(leg)
		leg.position = Vector3(side * 0.13, hip, 0)
		if seated:
			_round(leg, Vector3(0, -0.04, -0.19), Vector3(0.23, 0.23, 0.43), pants, 0.10)
			_round(leg, Vector3(0, -0.25, -0.33), Vector3(0.19, 0.37, 0.19), pants, 0.08)
			_round(leg, Vector3(0, -0.43, -0.40), Vector3(0.23, 0.15, 0.34), leather, 0.07)
		else:
			_round(leg, Vector3(0, -0.26, 0), Vector3(0.23, 0.55, 0.23), pants, 0.10)
			_round(leg, Vector3(0, -0.57, -0.025), Vector3(0.24, 0.30, 0.25), leather, 0.09)
			_round(leg, Vector3(0, -0.675, -0.09), Vector3(0.26, 0.15, 0.38), leather, 0.07)
		legs.append(leg)

func walk(delta: float, moving: bool, carrying: bool) -> void:
	if moving:
		clock += delta * 10.0
	var wave := sin(clock) * 0.45 if moving else 0.0
	position.y = lerpf(position.y, absf(cos(clock)) * 0.027 if moving else 0.0, 1.0 - exp(-14.0 * delta))
	for i in legs.size():
		var swing := wave * (1.0 if i == 0 else -1.0)
		legs[i].rotation.x = lerpf(legs[i].rotation.x, swing, 1.0 - exp(-14.0 * delta))
		var arm_swing := -0.75 if carrying and i == 1 else -swing * 0.7
		arms[i].rotation.x = lerpf(arms[i].rotation.x, arm_swing, 1.0 - exp(-14.0 * delta))

func _round(parent: Node3D, pos: Vector3, size: Vector3, color: Color, bevel: float) -> MeshInstance3D:
	return _part(parent, pos, SOFT.rounded_box(size, bevel), color)

func _ball(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 24
	mesh.rings = 12
	var part := _part(parent, pos, mesh, color)
	part.scale = size
	return part

func _part(parent: Node3D, pos: Vector3, mesh: Mesh, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.86
	part.material_override = material
	part.position = pos
	parent.add_child(part)
	return part
