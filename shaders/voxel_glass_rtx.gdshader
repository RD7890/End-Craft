shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D normal_atlas : hint_normal, filter_nearest, repeat_disable;
uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;

uniform float refraction_amount : hint_range(0.0, 0.08) = 0.025;

void fragment() {
	vec2 local_uv = clamp(fract(UV), vec2(0.016), vec2(0.984));
	vec2 atlas_uv = (UV2 + local_uv) / vec2(8.0, 4.0);

	vec4 tex_col = texture(albedo_atlas, atlas_uv);
	vec3 tex_n = texture(normal_atlas, atlas_uv).rgb;
	NORMAL_MAP = tex_n;
	NORMAL_MAP_DEPTH = 0.8;

	vec2 n_off = tex_n.xy * 2.0 - 1.0;
	vec3 refracted = texture(SCREEN_TEXTURE, clamp(SCREEN_UV + n_off * refraction_amount, vec2(0.005), vec2(0.995))).rgb;
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);

	ALBEDO = mix(refracted * vec3(0.72, 0.92, 1.0), tex_col.rgb, tex_col.a * 0.65);
	ROUGHNESS = 0.06;
	METALLIC = 0.15;
	SPECULAR = 0.95;
	EMISSION = COLOR.rgb * 0.25 + tex_col.rgb * fresnel * 0.55;
	ALPHA = clamp(tex_col.a + fresnel * 0.35, 0.25, 0.92);
}
