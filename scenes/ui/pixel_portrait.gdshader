shader_type canvas_item;
// 以原图直接采样，只给立绘添加说话时的竖向跳动。

uniform float cell_px = 3.0;
uniform vec2 rect_size = vec2(144.0, 144.0);
uniform float bob = 0.0;

varying vec4 v_mod;

void vertex() {
	v_mod = COLOR;
}

void fragment() {
	float rows = max(floor(rect_size.y / cell_px), 1.0);
	vec2 uv = UV;
	uv.y += bob / rows;
	COLOR = texture(TEXTURE, clamp(uv, vec2(0.0), vec2(1.0))) * v_mod;
}
