shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;

uniform sampler2D scene_color : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D scene_depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform float pixel_size = 1.0;
uniform float focus_height = 3.24;
uniform vec3 ink : source_color = vec3(0.015, 0.020, 0.030);

vec3 eye_point(vec2 uv, mat4 inverse_projection) {
	float d = texture(scene_depth, uv).r;
	if (d <= 0.00001) {
		return vec3(0.0);
	}
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(uv, d) * 2.0 - 1.0;
	#else
		vec3 ndc = vec3(uv * 2.0 - 1.0, d);
	#endif
	vec4 point = inverse_projection * vec4(ndc, 1.0);
	return point.xyz / point.w;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 texel = pixel_size / vec2(textureSize(scene_color, 0));
	vec2 snapped = (floor(SCREEN_UV / texel) + 0.5) * texel;
	vec3 view = eye_point(snapped, INV_PROJECTION_MATRIX);
	float center = -view.z;
	float occlusion = 0.0;
	float silhouette = 0.0;
	vec3 color = texture(scene_color, snapped).rgb;
	vec3 contrast = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		vec2 axis = i < 2 ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
		vec2 near_uv = snapped + axis * (i % 2 == 0 ? 1.0 : -1.0) * texel;
		float near_depth = -eye_point(near_uv, INV_PROJECTION_MATRIX).z;
		if (center <= 0.0 && near_depth > 0.0) {
			silhouette = 1.0;
		} else if (center > 0.0 && near_depth > 0.0) {
			occlusion = max(occlusion, smoothstep(0.035, 0.13, center - near_depth));
			float same_plane = 1.0 - smoothstep(0.018, 0.037, abs(center - near_depth));
			contrast += (color - texture(scene_color, near_uv).rgb) * same_plane;
		}
	}
	float world_y = (INV_VIEW_MATRIX * vec4(view, 1.0)).y;
	float gallery = exp(-pow((world_y - focus_height) / 0.39, 2.0));
	color = clamp(color + contrast * 0.135, 0.0, 1.0) * mix(0.82, 1.045, gallery);
	ALBEDO = center > 0.0 ? mix(color, ink, occlusion * 0.70) : ink;
	ALPHA = center > 0.0 ? 1.0 : silhouette;
}
