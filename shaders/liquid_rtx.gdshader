shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D DEPTH_TEXTURE : hint_depth_texture, filter_nearest;

uniform vec3 shallow_color : source_color = vec3(0.10, 0.72, 0.84);
uniform vec3 deep_color : source_color = vec3(0.02, 0.09, 0.22);
uniform vec3 foam_color : source_color = vec3(0.68, 0.96, 1.0);
uniform float wave_speed = 0.65;
uniform float refraction_strength : hint_range(0.0, 0.12) = 0.035;
uniform float beer_absorption : hint_range(0.05, 2.0) = 0.38;
uniform float sun_shininess = 180.0;
uniform float rtx_enabled = 1.0;

varying vec3 v_world_pos;

// Procedural multi-directional ripple height for crisp mobile-safe water normals
float wave_height(vec2 p, float t) {
	float h = 0.0;
	h += sin(p.x * 1.9 + t * 1.4 + cos(p.y * 1.3 + t)) * 0.35;
	h += sin(p.y * 2.7 - t * 1.7 + sin(p.x * 2.1 - t * 0.8)) * 0.28;
	h += cos((p.x + p.y) * 4.3 + t * 2.3) * 0.14;
	h += sin((p.x - p.y) * 6.5 - t * 2.9) * 0.08;
	return h;
}

vec3 compute_water_normal(vec2 p, float t) {
	float e = 0.07;
	float h0 = wave_height(p, t);
	float hx = wave_height(p + vec2(e, 0.0), t);
	float hz = wave_height(p + vec2(0.0, e), t);
	vec3 n = normalize(vec3((h0 - hx) * 1.15, 1.0, (h0 - hz) * 1.15));
	return vec3(n.x * 0.5 + 0.5, n.z * 0.5 + 0.5, n.y * 0.5 + 0.5);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float ripple = wave_height(v_world_pos.xz, TIME * wave_speed);
	VERTEX.y += ripple * 0.055 - 0.08;
}

void fragment() {
	float t = TIME * wave_speed;
	vec3 tangent_n = compute_water_normal(v_world_pos.xz, t);
	vec2 n_offset = tangent_n.xy * 2.0 - 1.0;

	if (rtx_enabled > 0.5) {
		NORMAL_MAP = tangent_n;
		NORMAL_MAP_DEPTH = 1.1;
	}

	// Linearize Vulkan Reverse-Z Depth
	float raw_depth = texture(DEPTH_TEXTURE, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
	vec4 view_pos = INV_PROJECTION_MATRIX * ndc;
	float scene_depth = -view_pos.z / view_pos.w;
	float water_depth = -VERTEX.z;
	float depth_diff = max(0.0, scene_depth - water_depth);

	// Beer's-Law depth tint
	float absorption = exp(-depth_diff * beer_absorption);
	vec3 water_body = mix(deep_color, shallow_color, clamp(absorption, 0.0, 1.0));

	// Screen-space refraction (clamped safely)
	vec2 refract_uv = clamp(SCREEN_UV + n_offset * refraction_strength * clamp(depth_diff, 0.0, 1.0), vec2(0.005), vec2(0.995));
	vec3 under_col = texture(SCREEN_TEXTURE, refract_uv).rgb;

	// Caustic shimmer on shallow beds
	float caustic = pow(max(0.0, sin(v_world_pos.x * 3.8 + t * 2.0) * cos(v_world_pos.z * 3.8 - t * 1.7)), 3.0);
	under_col += shallow_color * caustic * 0.35 * absorption;

	vec3 refracted = mix(water_body, under_col * mix(vec3(0.45, 0.85, 0.95), vec3(1.0), absorption), clamp(absorption * 0.78 + 0.12, 0.0, 0.92));

	// Fresnel reflection of sky & pseudo-SSR tint
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 4.0);
	vec2 reflect_uv = clamp(vec2(SCREEN_UV.x + n_offset.x * 0.08, max(0.02, SCREEN_UV.y - abs(n_offset.y) * 0.12 - 0.15)), vec2(0.005), vec2(0.995));
	vec3 pseudo_ssr = texture(SCREEN_TEXTURE, reflect_uv).rgb;
	vec3 sky_reflect = mix(vec3(0.16, 0.36, 0.56), pseudo_ssr, 0.45 * rtx_enabled);

	// Shoreline glowing foam
	float foam_mask = smoothstep(0.42, 0.02, depth_diff);
	float foam_noise = sin(v_world_pos.x * 7.0 + t * 3.0) * cos(v_world_pos.z * 7.0 - t * 2.5) * 0.5 + 0.5;
	float foam = foam_mask * smoothstep(0.25, 0.75, foam_noise + (1.0 - depth_diff));

	vec3 final_col = mix(refracted, sky_reflect, clamp(fresnel * 0.85 + 0.08, 0.0, 0.92));
	final_col = mix(final_col, foam_color, clamp(foam * 0.75, 0.0, 1.0));

	ALBEDO = final_col;
	ROUGHNESS = 0.06;
	METALLIC = 0.18;
	SPECULAR = 0.95;
	EMISSION = COLOR.rgb * 0.25 + foam_color * foam * 0.35 + shallow_color * caustic * 0.08;
	ALPHA = clamp(0.84 + fresnel * 0.16 + foam * 0.15, 0.75, 0.98);
}
