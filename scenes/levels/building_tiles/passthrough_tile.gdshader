shader_type canvas_item;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	COLOR = texture(TEXTURE, UV) * v_modulate;
}
