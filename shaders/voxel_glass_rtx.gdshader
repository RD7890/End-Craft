shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_atlas : source_color, filter_nearest, repeat_disable;

void fragment() {
	vec2 local_uv = clamp(fract(UV), vec2(0.032), vec2(0.968));
	vec2 atlas_uv = (UV2 + local_uv) / vec2(8.0, 4.0);
	vec4 tex_col = texture(albedo_atlas, atlas_uv);
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);

	ALBEDO = tex_col.rgb;
	ROUGHNESS = 0.08;
	METALLIC = 0.10;
	SPECULAR = 0.85;
	EMISSION = tex_col.rgb * (0.18 + fresnel * 0.35);
	ALPHA = clamp(tex_col.a + fresnel * 0.25, 0.24, 0.92);
}
