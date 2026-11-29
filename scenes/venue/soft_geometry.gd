extends RefCounted
## Shared, dimension-aware bevel meshes: smooth normals and actual rounded silhouettes.
static var _cache: Dictionary = {}

static func rounded_box(size: Vector3, bevel: float, subdivisions: int = 3) -> ArrayMesh:
	var radius := minf(bevel, minf(size.x, minf(size.y, size.z)) * 0.49)
	var key := str(size) + ":" + str(radius) + ":" + str(subdivisions)
	if _cache.has(key):
		return _cache[key]
	var half := size * 0.5
	var core := half - Vector3.ONE * radius
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offset := 0
	for n in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var normal: Vector3 = n
		var u := Vector3.UP if absf(normal.y) < 0.5 else Vector3.RIGHT
		var v := normal.cross(u)
		var a := half.dot(u.abs())
		var b := half.dot(v.abs())
		var depth := half.dot(normal.abs())
		var us := _samples(a, radius, subdivisions)
		var vs := _samples(b, radius, subdivisions)
		for y in vs:
			for x in us:
				var p := normal * depth + u * x + v * y
				var center := p.clamp(-core, core)
				var rounded_normal := (p - center).normalized()
				st.set_normal(rounded_normal)
				st.add_vertex(center + rounded_normal * radius)
		for j in range(vs.size() - 1):
			for i in range(us.size() - 1):
				var p := offset + j * us.size() + i
				var q := p + us.size()
				for index in [p, q, p + 1, p + 1, q, q + 1]:
					st.add_index(index)
		offset += us.size() * vs.size()
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh

static func _samples(half: float, radius: float, subdivisions: int) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	for i in range(subdivisions + 1):
		values.append(-half + radius * i / float(subdivisions))
	for i in range(subdivisions + 1):
		values.append(half - radius + radius * i / float(subdivisions))
	return values
