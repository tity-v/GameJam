shader_type canvas_item;
render_mode unshaded;
uniform float stage : hint_range(0.0, 1.0) = 0.0;
varying vec2 room_position;

void vertex() {
	room_position = VERTEX;
}

float ridge(float x) {
	return abs(fract(x) * 2.0 - 1.0);
}

void fragment() {
	vec2 p = floor(room_position / 2.0) * 2.0;
	vec2 sun = vec2(836.0 + stage * 46.0, 448.0 - stage * 275.0);
	float height = clamp(p.y / 535.0, 0.0, 1.0);
	vec3 sky = mix(vec3(0.25, 0.29, 0.43), vec3(0.76, 0.48, 0.54), height);
	sky = mix(sky, vec3(0.98, 0.70, 0.49), smoothstep(0.46, 1.0, height + stage * 0.18));
	float radius = length(p - sun);
	sky += vec3(0.13, 0.09, 0.03) * exp(-radius / 114.0);
	if (radius < 29.0) { sky = vec3(1.0, 0.89, 0.66); }
	// 细长云带顺着风向拉开，错开日轮中心。
	float cloud = sin(p.x * 0.013 + p.y * 0.017) + sin(p.x * 0.030 - p.y * 0.021) * 0.4;
	float band = mod(p.y + floor(p.x / 66.0) * 2.0, 78.0);
	if (cloud > 0.28 && band < 2.0 + cloud * 4.0) {
		sky = mix(sky, vec3(0.99, 0.81, 0.70), 0.42);
	}
	float x = p.x + stage * 44.0;
	float far_ridge = 368.0 + ridge(x / 430.0) * 82.0 + ridge(x / 154.0) * 22.0;
	if (p.y > far_ridge) { sky = vec3(0.64, 0.48, 0.56); }
	float near_ridge = 444.0 + ridge(x / 365.0) * 70.0 + ridge(x / 96.0) * 15.0;
	if (p.y > near_ridge) { sky = vec3(0.43, 0.38, 0.49); }
	float block = floor(x / 54.0);
	float roof = 534.0 + 38.0 * sin(block * 17.0) + step(43.0, mod(x,54.0)) * 11.0;
	if (p.y >= roof) {
		sky = vec3(0.28, 0.29, 0.37);
		if (mod(x, 18.0) < 4.0 && mod(p.y - roof, 21.0) < 6.0) { sky *= 1.20; }
	}
	COLOR = vec4(sky, 1.0);
}
