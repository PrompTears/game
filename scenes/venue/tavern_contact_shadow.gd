extends MeshInstance3D
## Cheap soft contact patch, shared by all toy characters and furniture.
static var _shared_material: ShaderMaterial
static var _shared_mesh: PlaneMesh

func setup(dimensions: Vector2, opacity: float = 1.0) -> void:
	if _shared_mesh == null:
		_shared_mesh = PlaneMesh.new()
		_shared_mesh.size = Vector2.ONE
	if _shared_material == null:
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
instance uniform float strength : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	float r = length((UV - vec2(0.5)) * 2.0);
	ALBEDO = vec3(0.27, 0.19, 0.14);
	ALPHA = (1.0 - smoothstep(0.12, 1.0, r)) * 0.34 * strength;
}
"""
		_shared_material = ShaderMaterial.new()
		_shared_material.shader = shader
	mesh = _shared_mesh
	material_override = _shared_material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scale = Vector3(dimensions.x, 1.0, dimensions.y)
	set_instance_shader_parameter("strength", opacity)
	position.y = 0.008
