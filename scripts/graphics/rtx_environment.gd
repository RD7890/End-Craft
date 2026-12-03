class_name RTXEnvironment
extends Node3D

## Manages the RTX-style WorldEnvironment (ACES Tonemapping, HDR Glow/Bloom,
## Procedural Cosmic Sky, Atmospheric Depth Fog), Sun/Moon DirectionalLight3D,
## Dynamic ReflectionProbe, and Floating Aether Spore Particles.

var world_env: WorldEnvironment
var env: Environment
var sky_mat: ShaderMaterial
var sun_light: DirectionalLight3D
var reflection_probe: ReflectionProbe
var spore_particles: GPUParticles3D

var time_of_day: float = 0.28 # 0.0=midnight, 0.25=dawn, 0.5=noon, 0.75=sunset
var auto_cycle: bool = true
var cycle_speed: float = 0.0045
var rtx_enabled: bool = true

var _player: Node3D
var _probe_timer: float = 0.0


func _ready() -> void:
	_setup_sky_and_environment()
	_setup_sun()
	_setup_reflection_probe()
	_setup_aether_spores()
	_apply_time_of_day()


func set_follow_target(target: Node3D) -> void:
	_player = target


func _setup_sky_and_environment() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky_rtx.gdshader") as Shader

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# ACES Filmic Tonemapper + Multi-Pass HDR Bloom for RTX crystal & rune glow
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env.tonemap_white = 6.0

	env.glow_enabled = true
	env.glow_intensity = 0.65
	env.glow_strength = 0.92
	env.glow_bloom = 0.25
	env.glow_hdr_threshold = 0.95
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# Atmospheric depth fog for floating islands depth perception
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.28, 0.56, 0.74)
	env.fog_density = 0.0045
	env.fog_depth_begin = 24.0
	env.fog_depth_end = 135.0
	env.fog_sky_affect = 0.35

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


func _setup_sun() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 90.0
	sun_light.shadow_bias = 0.04
	sun_light.light_energy = 1.55
	add_child(sun_light)


func _setup_reflection_probe() -> void:
	reflection_probe = ReflectionProbe.new()
	reflection_probe.name = "DynamicReflectionProbe"
	reflection_probe.size = Vector3(64, 48, 64)
	reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	reflection_probe.intensity = 0.85
	reflection_probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	add_child(reflection_probe)


func _setup_aether_spores() -> void:
	spore_particles = GPUParticles3D.new()
	spore_particles.name = "AetherSpores"
	spore_particles.amount = 90
	spore_particles.lifetime = 5.5
	spore_particles.visibility_aabb = AABB(Vector3(-18, -10, -18), Vector3(36, 20, 36))

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(14, 7, 14)
	pmat.gravity = Vector3(0, 0.22, 0)
	pmat.initial_velocity_min = 0.2
	pmat.initial_velocity_max = 0.7
	pmat.scale_min = 0.5
	pmat.scale_max = 1.4
	spore_particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smat.albedo_color = Color(0.45, 0.96, 1.0, 0.85)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	quad.material = smat
	spore_particles.draw_pass_1 = quad

	add_child(spore_particles)


func set_rtx_quality(enabled: bool) -> void:
	rtx_enabled = enabled
	env.glow_enabled = enabled
	env.fog_enabled = enabled
	sun_light.shadow_enabled = enabled
	spore_particles.emitting = enabled
	reflection_probe.visible = enabled


func set_time_preset(preset_time: float, auto: bool) -> void:
	time_of_day = preset_time
	auto_cycle = auto
	_apply_time_of_day()


func _process(delta: float) -> void:
	if auto_cycle:
		time_of_day = fmod(time_of_day + delta * cycle_speed, 1.0)
	_apply_time_of_day()

	if _player:
		spore_particles.global_position = _player.global_position + Vector3(0, 2.0, 0)
		_probe_timer += delta
		if _probe_timer > 3.5 and rtx_enabled:
			_probe_timer = 0.0
			reflection_probe.global_position = _player.global_position + Vector3(0, 2.0, 0)
			reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE


func _apply_time_of_day() -> void:
	# Convert time_of_day (0.25=sunrise, 0.5=noon, 0.75=sunset, 0.0=midnight)
	var angle := (time_of_day - 0.25) * TAU
	var sun_dir := Vector3(cos(angle) * 0.65, sin(angle), 0.42).normalized()

	var active_dir := sun_dir if sun_dir.y >= -0.05 else (-sun_dir).normalized()
	var up_vec := Vector3.FORWARD if absf(active_dir.y) > 0.98 else Vector3.UP
	sun_light.look_at_from_position(Vector3.ZERO, -active_dir, up_vec)

	var elev := sun_dir.y
	var day_f := clampf((elev + 0.1) / 0.55, 0.0, 1.0)
	var sunset_f := clampf(1.0 - absf(elev - 0.08) * 4.0, 0.0, 1.0)

	var sun_col := Color(1.0, 0.96, 0.88).lerp(Color(1.0, 0.52, 0.28), sunset_f)
	var moon_col := Color(0.36, 0.58, 0.96)
	sun_light.light_color = moon_col.lerp(sun_col, day_f)
	sun_light.light_energy = lerpf(0.55, 1.65, day_f)

	env.fog_light_color = Color(0.06, 0.08, 0.18).lerp(Color(0.32, 0.62, 0.80), day_f).lerp(Color(0.75, 0.40, 0.35), sunset_f * 0.6)
	sky_mat.set_shader_parameter("time_of_day", time_of_day)
	sky_mat.set_shader_parameter("sun_color", sun_col)
