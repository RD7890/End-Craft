shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_atlas : source_color, filter_nearest, repeat_disable;
uniform sampler2D normal_atlas : hint_normal, filter_nearest, repeat_disable;
uniform sampler2D rme_atlas : filter_nearest, repeat_disable;

uniform float emission_power : hint_range(0.0, 6.0) = 2.6;
uniform float gi_boost : hint_range(0.0, 2.5) = 0.88;
uniform float rtx_fresnel_strength : hint_range(0.0, 2.0) = 0.42;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.05;
uniform float sky_ambient_floor : hint_range(0.0, 0.5) = 0.10;
uniform float rtx_enabled = 1.0;

// Resonance Sonar Pulse uniforms
uniform vec3 pulse_origin = vec3(0.0, -9999.0, 0.0);
uniform float pulse_radius = -10.0;
uniform float pulse_intensity = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// UV2 stores atlas grid coordinates (tx, ty) in [0..7, 0..3]
	vec2 local_uv = clamp(fract(UV), vec2(0.016), vec2(0.984));
	vec2 atlas_uv = (UV2 + local_uv) / vec2(8.0, 4.0);

	vec4 tex_albedo = texture(albedo_atlas, atlas_uv);
	vec3 tex_normal = texture(normal_atlas, atlas_uv).rgb;
	vec4 rme = texture(rme_atlas, atlas_uv); // R=roughness, G=metallic, B=emission, A=height

	float ao = clamp(COLOR.a, 0.25, 1.0);
	vec3 voxel_gi = COLOR.rgb;

	ALBEDO = tex_albedo.rgb * ao;

	if (rtx_enabled > 0.5) {
		NORMAL_MAP = tex_normal;
		NORMAL_MAP_DEPTH = normal_strength;
		ROUGHNESS = clamp(rme.r, 0.05, 0.98);
		METALLIC = clamp(rme.g, 0.0, 1.0);
		SPECULAR = mix(0.35, 0.92, 1.0 - ROUGHNESS);
	} else {
		ROUGHNESS = 0.85;
		METALLIC = 0.0;
		SPECULAR = 0.25;
	}

	// Animated HDR emission on crystals, runes, magma, and waystones
	float pulse_wave = 0.85 + 0.15 * sin(TIME * 3.0 + v_world_pos.x * 0.65 + v_world_pos.z * 0.65 + v_world_pos.y * 0.4);
	float emit_mask = rme.b;

	// Grazing Fresnel reflection sheen (stronger on smooth/metallic surfaces)
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 4.0);
	float gloss = (1.0 - ROUGHNESS) * rtx_enabled;
	vec3 rim_sheen = vec3(0.45, 0.82, 1.0) * fresnel * gloss * rtx_fresnel_strength * (0.3 + 0.7 * max(voxel_gi.r, max(voxel_gi.g, voxel_gi.b)));

	// Colored Voxel GI bounce + sky ambient floor so caves glow with crystal light
	vec3 gi_contribution = tex_albedo.rgb * (voxel_gi * gi_boost + vec3(sky_ambient_floor)) * ao;
	vec3 emissive_core = tex_albedo.rgb * (emit_mask * emission_power * pulse_wave);

	// Resonance Sonar Pulse wave highlight (reveals ores & crystals!)
	vec3 sonar_glow = vec3(0.0);
	if (pulse_intensity > 0.01) {
		float dist = distance(v_world_pos, pulse_origin);
		float ring = smoothstep(3.0, 0.0, abs(dist - pulse_radius));
		float ore_boost = smoothstep(0.15, 0.5, emit_mask + METALLIC * 0.8);
		sonar_glow += vec3(0.25, 0.95, 1.0) * ring * 1.4 * pulse_intensity;
		if (dist < pulse_radius) {
			sonar_glow += vec3(1.0, 0.78, 0.30) * ore_boost * pulse_intensity * 1.2;
		}
	}

	EMISSION = gi_contribution + emissive_core + rim_sheen + sonar_glow;
}
