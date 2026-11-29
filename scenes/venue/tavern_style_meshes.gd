extends RefCounted
## Shared visual meshes. No gameplay geometry or collision changes.
const SOFT = preload("res://scenes/venue/soft_geometry.gd")
static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}

static func material(color: Color, _unused: bool) -> StandardMaterial3D:
	var key := str(color)
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.72
		_materials[key] = mat
	return _materials[key]

static func shape(kind: String, _unused: bool) -> Mesh:
	var key := kind
	if _meshes.has(key):
		return _meshes[key]
	var mesh: Mesh
	match kind:
		"head", "boot", "buckle":
			mesh = SOFT.rounded_box(Vector3.ONE, 0.44 if kind == "head" else 0.23, 4)
		"hat":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.11
			cone.bottom_radius = 0.5
			cone.height = 1.0
			cone.radial_segments = 32
			mesh = cone
		"brim", "belt":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = 32
			mesh = cylinder
		_:
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			sphere.radial_segments = 28
			sphere.rings = 14
			mesh = sphere
	_meshes[key] = mesh
	return mesh
