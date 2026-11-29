extends RefCounted
## Shared visual meshes. No gameplay geometry or collision changes.
const SOFT = preload("res://scenes/venue/soft_geometry.gd")
static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}

static func material(color: Color, polygonal: bool) -> StandardMaterial3D:
	var key := str(color) + str(polygonal)
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.95 if polygonal else 0.72
		_materials[key] = mat
	return _materials[key]

static func shape(kind: String, polygonal: bool) -> Mesh:
	var key := kind + str(polygonal)
	if _meshes.has(key):
		return _meshes[key]
	var mesh: Mesh
	match kind:
		"head", "boot", "buckle":
			mesh = SOFT.rounded_box(Vector3.ONE, 0.44 if kind == "head" else 0.23, 1 if polygonal else 4)
		"hat":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.11
			cone.bottom_radius = 0.5
			cone.height = 1.0
			cone.radial_segments = 8 if polygonal else 32
			mesh = cone
		"brim", "belt":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = 10 if polygonal else 32
			mesh = cylinder
		_:
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			sphere.radial_segments = 8 if polygonal else 28
			sphere.rings = 5 if polygonal else 14
			mesh = sphere
	if polygonal:
		mesh = faceted(mesh)
	_meshes[key] = mesh
	return mesh

static func faceted(source: Mesh) -> ArrayMesh:
	# One face normal per triangle; skip degenerate pole triangles.
	var result := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var count := indices.size() if not indices.is_empty() else vertices.size()
		for i in range(0, count - 2, 3):
			var a := vertices[indices[i] if not indices.is_empty() else i]
			var b := vertices[indices[i+1] if not indices.is_empty() else i+1]
			var c := vertices[indices[i+2] if not indices.is_empty() else i+2]
			var normal := (c-a).cross(b-a)
			if normal.length_squared() < 0.00000000001:
				continue
			normal = normal.normalized()
			for p in [a,b,c]:
				st.set_normal(normal)
				st.add_vertex(p)
		st.commit(result)
	return result
