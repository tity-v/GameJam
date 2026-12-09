shader_type canvas_item;
render_mode unshaded;

uniform int chapter = 1;
uniform vec2 view_shift;
uniform float dawn = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + 1.0), f.x), f.y);
}

vec3 pixel_stars(vec2 uv) {
	vec2 pixel = floor(uv * vec2(320.0, 176.0));
	vec2 cell = floor(pixel / 8.0);
	float seed = hash(cell + 11.8);
	if (seed < 0.80) {
		return vec3(0.0);
	}
	vec2 center = floor(vec2(hash(cell + 9.3), hash(cell - 12.5)) * 6.0) + 1.0;
	vec2 offset = abs(pixel - cell * 8.0 - center);
	float distance = offset.x + offset.y;
	float star = 1.0 - step(1.0, distance);
	float arms = step(0.987, seed) * (1.0 - step(2.0, distance)) * 0.23;
	float brightness = mix(0.24, 0.88, smoothstep(0.81, 0.995, seed));
	vec3 tint = mix(vec3(0.33, 0.44, 0.67), vec3(0.75, 0.77, 0.91), hash(cell + 31.7));
	return tint * max(star, arms) * brightness;
}

float ridge(float x, float seed) {
	float peaks = 1.0 - abs(noise(vec2(x * 5.4, seed)) * 2.0 - 1.0);
	return 0.50 * peaks + 0.33 * noise(vec2(x * 11.8, seed + 4.0))
		+ 0.17 * noise(vec2(x * 34.2, seed + 7.0));
}

vec3 mountains(vec2 uv, vec3 sky, bool dusk) {
	for (int i = 0; i < 3; i++) {
		float z = float(i) * 0.5;
		vec2 p = uv + view_shift * mix(0.20, 0.80, z);
		float y = mix(dusk ? 0.53 : 0.49, 0.84, z) - ridge(p.x, 5.3 + z * 8.1) * mix(0.13, 0.29, z);
		vec3 back = dusk ? vec3(0.63, 0.41, 0.52) : vec3(0.17, 0.22, 0.37);
		vec3 front = dusk ? vec3(0.24, 0.24, 0.38) : vec3(0.045, 0.066, 0.13);
		vec3 stone = mix(back, front, z);
		float haze = smoothstep(y + 0.015, y + 0.24, p.y);
		stone = mix(stone, sky, haze * mix(0.30, 0.12, z));
		sky = mix(sky, stone, smoothstep(y - 0.001, y + 0.0015, p.y));
	}
	return sky;
}

vec3 fireflies(vec2 uv) {
	vec3 lights = vec3(0.0);
	float side = step(0.5, uv.x);
	if (min(uv.x, 1.0 - uv.x) > 0.36) {
		return lights;
	}
	for (int i = 0; i < 18; i++) {
		float idx = float(i) + side * 23.0;
		float key = hash(vec2(idx, 7.6));
		bool close = i < 4;
		float cycle = TIME * mix(0.085, 0.14, key) + key * 17.0;
		float life = fract(cycle);
		float seed = floor(cycle);
		float visible = smoothstep(0.03, 0.25, life) * (1.0 - smoothstep(0.66, 0.96, life));
		float jitter = hash(vec2(seed, idx + 4.0));
		float edge = mix(0.038, close ? 0.154 : 0.21, hash(vec2(idx, seed + 2.9)));
		float height = close ? 0.09 + (float(i) + jitter * 0.78) * 0.225 : mix(0.045, 0.98, jitter);
		vec2 spawn = vec2(mix(edge, 1.0 - edge, side), height);
		spawn += vec2(sin(TIME * 0.62 + key * 13.0), cos(TIME * 0.48 + key * 19.0)) * (close ? 0.010 : 0.006);
		spawn.y -= life * (close ? 0.056 : 0.033);
		vec2 p = (uv + view_shift * (close ? 0.39 : 0.21) - spawn) * vec2(1.82, 1.0);
		float radius = close ? mix(0.009, 0.015, key) : mix(0.0055, i < 9 ? 0.0105 : 0.0075, key);
		float distance_in_radii = length(p) / radius;
		if (distance_in_radii > 5.0) {
			continue;
		}
		float core = 1.0 - smoothstep(0.25, 0.78, distance_in_radii);
		float glow = exp(-distance_in_radii * 1.8) * (close ? 0.80 : 0.38);
		float haze = exp(-distance_in_radii * 0.92) * (close ? 0.17 : 0.055);
		vec3 tint = mix(vec3(0.27, 0.73, 0.55), vec3(0.77, 0.84, 0.41), key);
		vec3 center = mix(tint, vec3(0.88, 1.0, 0.67), close ? 0.48 : 0.12);
		lights += (center * core * 0.72 + tint * (glow + haze)) * visible;
	}
	return lights;
}

void fragment() {
	vec2 uv = UV;
	vec3 col;
	if (chapter == 2) {
		col = fireflies(uv);
	} else if (chapter == 1) {
		vec2 sky_uv = uv + view_shift * 0.12;
		col = mix(vec3(0.029, 0.037, 0.10), vec3(0.17, 0.20, 0.34), smoothstep(0.03, 0.72, sky_uv.y));
		col += pixel_stars(sky_uv);
		col = mountains(uv, col, false);
	} else {
		vec2 sky_uv = uv + view_shift * 0.14;
		col = mix(vec3(0.34, 0.31, 0.53), vec3(0.76, 0.43, 0.51), smoothstep(0.03, 0.44, sky_uv.y));
		col = mix(col, vec3(0.98, 0.68, 0.53), smoothstep(0.28, 0.67, sky_uv.y));
		vec2 point = vec2(0.878, mix(0.57, 0.41, dawn));
		float dist = length((sky_uv - point) * vec2(1.82, 1.0));
		col += vec3(0.18, 0.10, 0.045) * exp(-dist * 7.6);
		float band = noise(vec2(sky_uv.x * 6.2 + TIME * 0.018, sky_uv.y * 94.0));
		col += vec3(0.066, 0.045, 0.035) * smoothstep(0.52, 0.83, band) * (1.0 - smoothstep(0.38, 0.62, sky_uv.y));
		col = mix(col, vec3(1.0, 0.90, 0.73), 1.0 - smoothstep(0.076, 0.078, dist));
		col = mountains(uv, col, true);
	}
	COLOR = vec4(col, 1.0);
}
