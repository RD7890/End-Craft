shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 water_color : source_color = vec3(0.14, 0.48, 0.86);
uniform vec3 sky_reflect_color : source_color = vec3(0.46, 0.76, 0.98);
uniform float wave_speed = 0.9;
uniform float rtx_enabled = 1.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(v_world_pos.x * 1.8 + TIME * 2.0) * cos(v_world_pos.z * 1.8 + TIME * 1.6) * 0.045 - 0.10;
}

void fragment() {
	float t = TIME * wave_speed;
	float w1 = sin(v_world_pos.x * 3.2 + t * 2.2) * cos(v_world_pos.z * 2.9 - t * 1.8);
	float w2 = cos((v_world_pos.x + v_world_pos.z) * 5.0 - t * 2.6);
	float shimmer = clamp((w1 + w2) * 0.25 + 0.5, 0.0, 1.0);

	if (rtx_enabled > 0.5) {
		NORMAL_MAP = normalize(vec3(w1 * 0.16 + 0.5, w2 * 0.16 + 0.5, 1.0));
		NORMAL_MAP_DEPTH = 0.7;
	}

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.2);
	vec3 col = mix(water_color, sky_reflect_color, clamp(fresnel * 0.75 + shimmer * 0.18, 0.0, 0.9));

	ALBEDO = col;
	ROUGHNESS = 0.08;
	METALLIC = 0.12;
	SPECULAR = 0.90;
	EMISSION = COLOR.rgb * 0.15 + sky_reflect_color * shimmer * 0.08;
	ALPHA = clamp(0.72 + fresnel * 0.22, 0.68, 0.92);
}
