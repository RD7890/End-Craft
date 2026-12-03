shader_type sky;

uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.84);
uniform vec3 day_zenith : source_color = vec3(0.22, 0.52, 0.92);
uniform vec3 day_horizon : source_color = vec3(0.66, 0.84, 0.98);
uniform vec3 night_zenith : source_color = vec3(0.02, 0.04, 0.10);
uniform vec3 night_horizon : source_color = vec3(0.07, 0.10, 0.22);

float hash31(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun_dir = normalize(LIGHT0_DIRECTION);
	float sun_elev = clamp(sun_dir.y, -1.0, 1.0);

	float day_f = smoothstep(-0.12, 0.30, sun_elev);
	float sunset_f = smoothstep(0.28, 0.0, abs(sun_elev)) * smoothstep(-0.20, 0.02, sun_elev);

	float h = clamp(dir.y, 0.0, 1.0);
	vec3 zenith = mix(night_zenith, day_zenith, day_f);
	vec3 horizon = mix(night_horizon, day_horizon, day_f);
	horizon = mix(horizon, vec3(0.96, 0.52, 0.30), sunset_f * 0.65);

	vec3 sky_col = mix(horizon, zenith, pow(h, 0.55));
	if (dir.y < 0.0) {
		sky_col = mix(horizon, horizon * 0.45, clamp(-dir.y * 2.0, 0.0, 1.0));
	}

	// Crisp sun disc + soft bloom
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float halo = pow(sun_dot, 16.0) * 0.25 + smoothstep(0.996, 0.9985, sun_dot) * 2.5;
	sky_col += sun_color * halo * smoothstep(-0.15, 0.05, sun_elev);

	// Soft Minecraft-like drifting high clouds
	if (dir.y > 0.04) {
		vec2 cloud_uv = dir.xz / (dir.y + 0.18) * 1.4 + vec2(TIME * 0.012, 0.0);
		float c = sin(cloud_uv.x * 2.3) * cos(cloud_uv.y * 2.1) + sin((cloud_uv.x - cloud_uv.y) * 1.4) * 0.5;
		float cloud_mask = smoothstep(0.55, 0.95, c) * smoothstep(0.04, 0.22, dir.y);
		vec3 cloud_col = mix(vec3(0.22, 0.26, 0.36), vec3(1.0, 0.99, 0.96), day_f);
		sky_col = mix(sky_col, cloud_col, cloud_mask * 0.55);
	}

	// Night stars
	float night_vis = 1.0 - day_f;
	if (night_vis > 0.05 && dir.y > 0.05) {
		float s = hash31(floor(dir * 220.0));
		if (s > 0.993) {
			sky_col += vec3(0.85, 0.92, 1.0) * night_vis;
		}
	}

	COLOR = sky_col;
}
