extends MeshInstance3D
## One depth-tested billboard per guest; no viewport or per-frame texture creation.
const SHADER = preload("res://scenes/venue/guest_progress.gdshader")
const QUEUE_ICON = preload("res://scenes/venue/icons/hourglass.svg")
const BEER_ICON = preload("res://scenes/venue/icons/beer.svg")
var _mat: ShaderMaterial
var _mode := ""
var _value := -1.0

func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.54, 0.60)
	mesh = quad
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func update_status(mode: String, progress: float) -> void:
	var value := clampf(progress, 0.0, 1.0)
	var mode_changed := mode != _mode
	if mode_changed:
		_mode = mode
		_mat.set_shader_parameter("symbol", QUEUE_ICON if mode == "queue" else BEER_ICON)
	if is_equal_approx(value, _value) and not mode_changed:
		return
	if not is_equal_approx(value, _value):
		_value = value
		_mat.set_shader_parameter("progress", value)
	var color := Color("65b5a0") if mode == "drink" else Color("e0a05d").lerp(Color("ce665b"), value)
	_mat.set_shader_parameter("fill_color", color)
