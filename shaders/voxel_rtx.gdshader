shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D normal_atlas : hint_normal, filter_nearest, repeat_disable;
uniform sampler2D rme_atlas : filter_nearest, repeat_disable;

uniform float emission_power : hint_range(0.0, 4.0) = 1.8;
uniform float gi_boost : hint_range(0.0, 2.0) = 0.65;
uniform float sky_ambient_floor : hint_range(0.0, 0.5) = 0.14;
uniform float rtx_enabled = 1.0;

void fragment() {
	vec2 local_uv = clamp(fract(UV), vec2(0.032), vec2(0.968));
	vec2 atlas_uv = (UV2 + local_uv) / vec2(8.0, 4.0);

	vec4 tex_albedo = texture(albedo_atlas, atlas_uv);
	float ao = clamp(COLOR.a, 0.35, 1.0);
	vec3 voxel_light = COLOR.rgb;

	ALBEDO = tex_albedo.rgb * ao;

	if (rtx_enabled > 0.5) {
		vec3 tex_normal = texture(normal_atlas, atlas_uv).rgb;
		vec4 rme = texture(rme_atlas, atlas_uv);
		NORMAL_MAP = tex_normal;
		NORMAL_MAP_DEPTH = 0.85;
		ROUGHNESS = clamp(rme.r, 0.08, 0.96);
		METALLIC = clamp(rme.g, 0.0, 1.0);
		SPECULAR = mix(0.25, 0.85, 1.0 - ROUGHNESS);
		float emit_mask = rme.b;
		EMISSION = tex_albedo.rgb * (voxel_light * gi_boost * ao + vec3(sky_ambient_floor * ao) + emit_mask * emission_power);
	} else {
		ROUGHNESS = 0.88;
		METALLIC = 0.0;
		SPECULAR = 0.15;
		EMISSION = tex_albedo.rgb * (voxel_light * 0.5 + vec3(0.18)) * ao;
	}
}
