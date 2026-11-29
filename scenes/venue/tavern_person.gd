extends Node3D
## Toy-like fantasy stand-ins. The visual rig never changes guest identity or interaction geometry.
const SHADOW = preload("res://scenes/venue/tavern_contact_shadow.gd")
const STYLE = preload("res://scenes/venue/tavern_style_meshes.gd")
var _body: MeshInstance3D
var _seated := false
var body_top := 1.75
var _color: Color
var _base_height := 1.75
var _ratio := -1.0
var _rich := false
var _visual: Node3D
var _parts: Array[Dictionary] = []
var _player := false
var _shadow: MeshInstance3D
var _variant := -1
var _clock := 0.0
var _stride := 0.0
var _limbs: Array[Dictionary] = []
var _accessories: Array[Dictionary] = []

func setup(color: Color, seated: bool = false, ratio: float = 1.0, base_height: float = 1.75) -> void:
	_seated = seated
	_base_height = base_height
	_color = color
	_player = base_height > 1.0
	# Keep the original body extent as a hidden measurement mesh for compatibility.
	_body = MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radial_segments = 8
	capsule.rings = 4
	_body.mesh = capsule
	_body.hide()
	add_child(_body)
	_visual = Node3D.new()
	add_child(_visual)
	add_to_group("tavern_person_visual")
	_build_visual()
	if not _seated:
		_shadow = SHADOW.new()
		add_child(_shadow)
		_shadow.setup(Vector2.ONE, 0.9)
	set_size_ratio(ratio)

func _part(kind: String, pos: Vector3, size: Vector3, color: Color, angle: float = 0.0, rich_only: bool = false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = STYLE.shape(kind, false)
	node.material_override = STYLE.material(color, false)
	node.position = pos
	node.scale = size
	node.rotation.z = angle
	_visual.add_child(node)
	_parts.append({"node": node, "kind": kind, "color": color, "rich": rich_only})
	node.visible = not rich_only or _rich
	return node

func _build_visual() -> void:
	var cream := Color("f1d8b5")
	var dark := Color("58483d")
	var coat := Color("43928c") if _player else _color
	var boots := Color("795848")
	# Large soft-square head, two dot eyes, short limbs. No realistic facial detail.
	_part("head", Vector3(0,0.755,0), Vector3(0.64,0.49,0.49), cream)
	for side in [-1, 1]:
		_part("ball", Vector3(side*0.137,0.702,-0.239), Vector3(0.048,0.066,0.024), Color("303837"))
		var arm := _part("ball", Vector3(side*0.235,0.351,0), Vector3(0.145,0.30,0.17), coat, side*0.20)
		var hand := _part("ball", Vector3(side*0.268,0.234,-0.018), Vector3(0.132,0.14,0.135), cream)
		var foot_z := -0.16 if _seated else -0.04
		var foot := _part("boot", Vector3(side*0.115,0.095,foot_z), Vector3(0.20,0.18,0.28), boots)
		_limbs.append({"arm":arm,"hand":hand,"foot":foot,"side":side,"a":arm.position,"h":hand.position,"f":foot.position})
	_part("ball", Vector3(0,0.35,0), Vector3(0.43,0.45,0.33), coat)
	_part("belt", Vector3(0,0.245,0), Vector3(0.40,0.058,0.32), dark)
	if _player:
		_part("boot", Vector3(0,0.32,-0.155), Vector3(0.29,0.29,0.045), Color("efe5cc"))
		_part("boot", Vector3(0,0.275,0.168), Vector3(0.21,0.045,0.024), Color("efe5cc"))
	else:
		_part("buckle", Vector3(0,0.245,-0.167), Vector3(0.082,0.070,0.035), Color("d9ad69"))
		# A compact green hat and gold necklace distinguish the wealthy guest.
		_part("brim", Vector3(0,0.93,0), Vector3(0.69,0.055,0.54), Color("397b55"), 0.0, true)
		_part("hat", Vector3(0,1.02,0), Vector3(0.42,0.18,0.40), Color("397b55"), 0.0, true)
		_part("belt", Vector3(0,0.47,0), Vector3(0.34,0.045,0.28), Color("f1c05a"), 0.0, true)

func _add_accessory(variant: int, kind: String, pos: Vector3, size: Vector3, color: Color, angle: float = 0.0) -> void:
	var node := _part(kind, pos, size, color, angle)
	_accessories.append({"node":node,"variant":variant})
	node.hide()

func set_variant(id: int) -> void:
	if _player:
		return
	var variant := posmod(id, 4)
	if _variant == variant:
		return
	if _accessories.is_empty():
		_add_accessory(0,"hat",Vector3(0,0.99,0),Vector3(0.51,0.36,0.48),Color("a74f45"))
		_add_accessory(0,"ball",Vector3(0,0.57,-0.20),Vector3(0.35,0.30,0.19),Color("81736a"))
		_add_accessory(1,"brim",Vector3(0,0.90,0),Vector3(0.78,0.085,0.65),Color("53658d"))
		_add_accessory(1,"hat",Vector3(0,1.06,0),Vector3(0.49,0.31,0.45),Color("53658d"))
		_add_accessory(2,"head",Vector3(0,0.83,0.05),Vector3(0.69,0.41,0.53),Color("51565b"))
		_add_accessory(2,"ball",Vector3(0,0.58,-0.20),Vector3(0.24,0.17,0.09),Color("51565b"))
		_add_accessory(3,"ball",Vector3(0,0.39,0.21),Vector3(0.39,0.37,0.24),Color("8b674c"))
		for side in [-1,1]:
			_add_accessory(3,"hat",Vector3(side*0.31,0.76,0),Vector3(0.14,0.24,0.12),Color("f1d8b5"),side*1.15)
	_variant = variant
	_apply_style()

func animate_motion(delta: float, speed: float, drinking: bool = false) -> void:
	_clock += delta * (3.0 + minf(speed,5.0)*2.5)
	_stride = lerpf(_stride, clampf(speed / 2.5,0,1),1.0-exp(-12.0*delta))
	var walk := _stride if not _seated else 0.0
	_visual.position.y = (0.48 if _seated else 0.0) + _body.mesh.height * (0.018*absf(sin(_clock))*walk + 0.005*sin(_clock))
	for limb in _limbs:
		var wave := sin(_clock)*float(limb.side)
		limb.foot.position = limb.f + Vector3(0,maxf(0,wave)*0.055*walk,-wave*0.10*walk)
		limb.arm.position = limb.a + Vector3(0,0,wave*0.065*walk)
		limb.hand.position = limb.h + Vector3(0,0,wave*0.09*walk)
		limb.arm.rotation.x = wave*0.35*walk
		if drinking and limb.side == 1:
			var sip := 0.5+0.5*sin(_clock*0.7)
			limb.hand.position += Vector3(-0.055,0.18*sip,-0.14*sip)
			limb.arm.rotation.x = -0.6*sip

func set_size_ratio(ratio: float) -> void:
	if is_equal_approx(_ratio, ratio):
		return
	_ratio = ratio
	var capsule: CapsuleMesh = _body.mesh
	capsule.radius = minf(0.26, _base_height * 0.19) * ratio
	capsule.height = _base_height * ratio
	var base := 0.48 if _seated else 0.0
	_body.position.y = base + capsule.height * 0.5
	_visual.position.y = base
	_visual.scale = Vector3.ONE * capsule.height
	body_top = base + capsule.height
	if _shadow != null:
		_shadow.scale = Vector3(capsule.height * 0.87, 1, capsule.height * 0.68)

func update_contact_shadow(grounded: bool) -> void:
	if _shadow != null:
		_shadow.visible = grounded

func set_rich(rich: bool) -> void:
	if _rich == rich:
		return
	_rich = rich
	_apply_style()

func _apply_style() -> void:
	for part in _parts:
		var node: MeshInstance3D = part.node
		var color: Color = part.color
		if not _player and color == _color:
			color = Color("63a16a") if _rich else [Color("a87854"),Color("627aa2"),Color("77758c"),Color("7e9b67")][maxi(0,_variant)]
		node.mesh = STYLE.shape(part.kind, false)
		node.material_override = STYLE.material(color, false)
		node.visible = not part.rich or _rich
	for part in _accessories:
		part.node.visible = not _rich and part.variant == _variant
