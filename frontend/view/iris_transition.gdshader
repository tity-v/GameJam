shader_type canvas_item;
render_mode unshaded;

uniform vec2 center = vec2(0.5, 0.5);
uniform float radius : hint_range(0.0, 1.6) = 1.35;
uniform float aspect = 1.81818;
uniform float feather = 0.022;
uniform vec3 bg_color = vec3(0.038, 0.047, 0.068);
uniform vec3 rim_color = vec3(0.62, 0.83, 0.80);
uniform float rim_strength = 0.32;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	vec2 delta = UV - center;
	vec2 scaled = vec2(delta.x * aspect, delta.y);
	float dist = length(scaled);

	float ang = atan(scaled.y, scaled.x);
	float wobble = (noise(vec2(ang * 5.0, radius * 4.0)) - 0.5) * 0.014;
	float r = max(0.0, radius + wobble);

	float mask = smoothstep(r - feather, r + feather, dist);
	if (radius <= 0.002) {
		mask = 1.0;
	}
	float edge = exp(-pow((dist - r) / max(0.006, feather * 1.35), 2.0)) * smoothstep(0.005, 0.04, radius) * (1.0 - smoothstep(1.1, 1.35, radius));
	vec3 col = bg_color + rim_color * edge * rim_strength;
	float alpha = clamp(mask + edge * rim_strength * 0.55, 0.0, 1.0);
	COLOR = vec4(col, alpha);
}
