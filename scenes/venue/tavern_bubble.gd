extends Node3D
## Fixed world anchor, depth-tested, without a live SubViewport.
var icon: Sprite3D
var progress_bar: MeshInstance3D

func _ready() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Ubuntu", "Ubuntu Sans", "DejaVu Sans"])
	font.font_weight = 800
	icon = Sprite3D.new()
	icon.texture = preload("res://scenes/venue/icons/key_e.svg")
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.pixel_size = 0.0038
	add_child(icon)
	var key := Label3D.new()
	key.text = "E"
	key.font = font
	key.font_size = 65
	key.outline_size = 0
	key.modulate = Color("354743")
	key.pixel_size = 0.0038
	key.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	key.position.z = 0.006
	key.render_priority = 1
	add_child(key)
	progress_bar = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.36, 0.045)
	progress_bar.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color("65b5a0")
	progress_bar.material_override = mat
	progress_bar.position.y = -0.24
	add_child(progress_bar)
	progress_bar.hide()
	hide()

func show_prompt(value: String, at: Vector3) -> void:
	visible = not value.is_empty()
	if visible:
		global_position = at


func set_progress(value: float) -> void:
	progress_bar.visible = value > 0.0
	progress_bar.scale.x = maxf(0.001, clampf(value, 0.0, 1.0))
