extends Node3D
## World-space contextual prompt, not a HUD.
var label: Label
var viewport: SubViewport

func _ready() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(512, 100)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("f8f3e5")
	style.border_color = Color("526968")
	style.set_border_width_all(3)
	style.set_corner_radius_all(25)
	style.content_margin_left = 16
	style.content_margin_right = 16
	panel.add_theme_stylebox_override("panel", style)
	viewport.add_child(panel)
	label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", Color("334b4c"))
	panel.add_child(label)
	var sprite := Sprite3D.new()
	sprite.texture = viewport.get_texture()
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.pixel_size = 0.0038
	sprite.shaded = false
	add_child(sprite)

func show_prompt(value: String, at: Vector3) -> void:
	visible = not value.is_empty()
	if visible:
		label.text = value
		global_position = at
