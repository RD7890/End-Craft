shader_type sky;

uniform float time_of_day : hint_range(0.0, 1.0) = 0.28;
uniform vec3 sun_color : source_color = vec3(1.0, 0.90, 0.72);
uniform vec3 day_zenith : source_color = vec3(0.08, 0.26, 0.58);
uniform vec3 day_horizon : source_color = vec3(0.38, 0.72, 0.88);
uniform vec3 night_zenith : source_color = vec3(0.02, 0.03, 0.09);
uniform vec3 night_horizon : source_color = vec3(0.09, 0.06, 0.22);
uniform vec3 aurora_color_a : source_color = vec3(0.15, 0.95, 0.80);
uniform vec3 aurora_color_b : source_color = vec3(0.65, 0.25, 1.0);

float hash31(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_elev = clamp(sun_dir.y, -1.0, 1.0);

	// Day/Sunset/Night blending
	float day_factor = smoothstep(-0.12, 0.35, sun_elev);
	float sunset_factor = smoothstep(0.32, 0.0, abs(sun_elev)) * smoothstep(-0.22, 0.02, sun_elev);

	float h = clamp(dir.y, 0.0, 1.0);
	float horizon_curve = pow(1.0 - h, 3.2);

	vec3 zenith = mix(night_zenith, day_zenith, day_factor);
	vec3 horizon = mix(night_horizon, day_horizon, day_factor);
	horizon = mix(horizon, vec3(0.95, 0.44, 0.28), sunset_factor * 0.72);

	vec3 sky_col = mix(zenith, horizon, horizon_curve);

	// Abyssal void glow below horizon
	if (dir.y < 0.0) {
		float down = clamp(-dir.y, 0.0, 1.0);
		sky_col = mix(horizon, vec3(0.02, 0.05, 0.12), smoothstep(0.0, 0.45, down));
	}

	// Sun disc & Mie scattering corona
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float sun_halo = pow(sun_dot, 12.0) * 0.45 + pow(sun_dot, 160.0) * 1.4;
	float sun_disc = smoothstep(0.9988, 0.9994, sun_dot) * 4.5;
	sky_col += sun_color * (sun_halo + sun_disc) * smoothstep(-0.18, 0.08, sun_elev);

	// Shattered Ringed Planet ("The End Moon")
	vec3 planet_dir = normalize(vec3(-0.55, 0.48, -0.68));
	float planet_ang = dot(dir, planet_dir);
	if (planet_ang > 0.972) {
		float r = acos(clamp(planet_ang, -1.0, 1.0)) / 0.235;
		if (r < 1.0) {
			vec3 p_local = normalize(dir - planet_dir * planet_ang);
			float band = sin(p_local.y * 18.0 + p_local.x * 6.0) * 0.5 + 0.5;
			float lit = clamp(dot(normalize(dir - planet_dir * 0.8), sun_dir) * 0.8 + 0.35, 0.12, 1.0);
			vec3 p_col = mix(vec3(0.28, 0.20, 0.46), vec3(0.55, 0.88, 0.98), band) * lit;
			sky_col = mix(sky_col, p_col, smoothstep(1.0, 0.94, r));
		}
	}

	// Diagonal glowing planet ring
	vec3 ring_normal = normalize(vec3(0.35, 0.85, 0.40));
	float plane_dist = abs(dot(dir - planet_dir * dot(dir, planet_dir), ring_normal));
	float ring_rad = length(dir - planet_dir);
	if (plane_dist < 0.022 && ring_rad > 0.16 && ring_rad < 0.36 && dot(dir, planet_dir) > 0.85) {
		float ring_alpha = smoothstep(0.022, 0.004, plane_dist) * smoothstep(0.16, 0.19, ring_rad) * smoothstep(0.36, 0.32, ring_rad);
		sky_col += vec3(0.45, 0.85, 1.0) * ring_alpha * 0.65;
	}

	// Night stars & Cosmic Aurora Ribbons
	float night_vis = 1.0 - day_factor * 0.88;
	if (dir.y > 0.02) {
		vec3 star_cell = floor(dir * 260.0);
		float s_val = hash31(star_cell);
		if (s_val > 0.992) {
			float twinkle = 0.65 + 0.35 * sin(TIME * 3.5 + s_val * 80.0);
			sky_col += vec3(0.80, 0.92, 1.0) * twinkle * night_vis * smoothstep(0.02, 0.25, dir.y) * 1.4;
		}

		// Swirling aurora curtain
		float wave_a = sin(dir.x * 5.0 + TIME * 0.18 + cos(dir.z * 4.0)) * 0.5 + 0.5;
		float wave_b = cos(dir.z * 6.0 - TIME * 0.14 + dir.x * 3.0) * 0.5 + 0.5;
		float band_mask = smoothstep(0.12, 0.45, dir.y) * smoothstep(0.85, 0.35, dir.y);
		vec3 aurora = mix(aurora_color_a, aurora_color_b, wave_b) * pow(wave_a, 2.2) * band_mask;
		sky_col += aurora * (0.28 + 0.65 * night_vis);
	}

	COLOR = sky_col;
}
