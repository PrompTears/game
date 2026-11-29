shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D symbol : source_color, filter_linear;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 fill_color : source_color = vec4(0.95, 0.55, 0.28, 1.0);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = abs(UV - vec2(0.5)) - vec2(0.37, 0.39);
	if (length(max(p, vec2(0.0))) + min(max(p.x, p.y), 0.0) > 0.10) {
		discard;
	}
	vec3 col = mix(vec3(1.0), fill_color.rgb, step(1.0 - progress, UV.y));
	vec2 icon_uv = (UV - vec2(0.10, 0.10)) / vec2(0.80, 0.80);
	if (all(greaterThanEqual(icon_uv, vec2(0.0))) && all(lessThanEqual(icon_uv, vec2(1.0)))) {
		vec4 tex = texture(symbol, icon_uv);
		col = mix(col, tex.rgb, tex.a);
	}
	ALBEDO = col;
}
