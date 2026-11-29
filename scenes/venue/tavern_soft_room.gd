extends Node3D
## Room style swaps visual resources only. Keep original node paths and transforms.
const SHADOW = preload("res://scenes/venue/tavern_contact_shadow.gd")
const SOFT = preload("res://scenes/venue/soft_geometry.gd")
const STYLE = preload("res://scenes/venue/tavern_style_meshes.gd")
var _entries: Array[Dictionary] = []
var _cache: Dictionary = {}
var _polygonal := false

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

func register_style_props(node: Node) -> void:
	if node is MeshInstance3D:
		var part := node as MeshInstance3D
		if part.mesh != null and part.material_override is StandardMaterial3D:
			var source: Mesh = part.mesh
			var key := source.get_instance_id()
			if not _cache.has(key):
				var low: Mesh = source
				if source is CylinderMesh:
					var cylinder := source.duplicate() as CylinderMesh
					cylinder.radial_segments = 10
					low = STYLE.faceted(cylinder)
				elif source is ArrayMesh:
					low = STYLE.faceted(SOFT.rounded_box(source.get_aabb().size, 0.12, 1))
				elif source is SphereMesh:
					var sphere := source.duplicate() as SphereMesh
					sphere.radial_segments = 8
					sphere.rings = 5
					low = STYLE.faceted(sphere)
				_cache[key] = low
			var color: Color = part.material_override.albedo_color
			_entries.append({"node":part,"soft":source,"poly":_cache[key],"color":color})
	for child in node.get_children():
		register_style_props(child)

func set_polygonal(polygonal: bool) -> void:
	_polygonal = polygonal
	for entry in _entries:
		var part: MeshInstance3D = entry.node
		part.mesh = entry.poly if polygonal else entry.soft
		part.material_override = STYLE.material(entry.color, polygonal)
	var env: Environment = $WorldEnvironment.environment
	env.ambient_light_energy = 0.52 if polygonal else 0.60
	env.ambient_light_color = Color("e4e9fa") if polygonal else Color("fff2df")
	var sun: DirectionalLight3D = $Sun
	sun.light_energy = 1.08 if polygonal else 1.0
	sun.light_color = Color("fff1d8") if polygonal else Color("fff6e8")
