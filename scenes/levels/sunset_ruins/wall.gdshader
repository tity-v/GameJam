shader_type canvas_item;
uniform float warmth : hint_range(0.0, 1.0) = 0.0;
varying vec2 room_position;

void vertex() {
	room_position = (MODEL_MATRIX * vec4(VERTEX,0.0,1.0)).xy;
}

void fragment() {
	vec4 tile = texture(TEXTURE, UV);
	vec2 p = floor(room_position);
	float value = dot(tile.rgb, vec3(0.30,0.59,0.11));
	vec3 base = mix(vec3(0.095,0.11,0.16), vec3(0.48,0.40,0.43),value);
	vec2 panel = mod(p + vec2(mod(floor(p.y / 64.0),2.0)*56.0,0.0),vec2(112.0,64.0));
	if (panel.x < 2.0 || panel.y > 61.0) { base *= 0.83; }
	float shaft = mod(p.x + p.y * (0.88 - warmth*0.42), 508.0);
	float light = (1.0-smoothstep(12.0,94.0,shaft)) * (0.24+warmth*0.46);
	// 墙根的潮气带出蓝绿反光，越靠近夕照越淡。
	float damp = smoothstep(350.0, 635.0, p.y) * (1.0 - light);
	base = mix(base, vec3(0.10, 0.19, 0.21) + value * vec3(0.17, 0.18, 0.21), damp * 0.78);
	base += vec3(0.25,0.145,0.085)*light;
	COLOR = vec4(base,tile.a);
}
