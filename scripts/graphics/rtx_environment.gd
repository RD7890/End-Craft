class_name RTXEnvironment
extends Node3D

## Lightweight Mobile-Friendly Environment: clean Minecraft daylight sky,
## ACES tonemapping, optional directional shadows & subtle HDR bloom, zero ReflectionProbe lag.

var world_env: WorldEnvironment
var env: Environment
var sky_mat: ShaderMaterial
var sun_light: DirectionalLight3D

var time_of_day: float = 0.42
var auto_cycle: bool = false
var cycle_speed: float = 0.0025
var rtx_enabled: bool = true


func _ready() -> void:
	_setup_sky_and_environment()
	_setup_sun()
	_apply_time_of_day()


func set_follow_target(_target: Node3D) -> void:
	pass


func _setup_sky_and_environment() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky_rtx.gdshader") as Shader

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.65
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 4.0

	# Glow disabled by default for maximum mobile FPS; user can enable in Settings
	env.glow_enabled = false
	env.glow_intensity = 0.45
	env.glow_bloom = 0.15

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.64, 0.82, 0.96)
	env.fog_density = 0.0035
	env.fog_depth_begin = 28.0
	env.fog_depth_end = 78.0
	env.fog_sky_affect = 0.25

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


func _setup_sun() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun_light.directional_shadow_max_distance = 44.0
	sun_light.shadow_bias = 0.05
	sun_light.light_energy = 1.35
	add_child(sun_light)


func set_rtx_quality(enabled: bool) -> void:
	rtx_enabled = enabled
	sun_light.shadow_enabled = enabled


func set_bloom_enabled(enabled: bool) -> void:
	env.glow_enabled = enabled


func set_time_preset(preset_time: float, auto: bool) -> void:
	time_of_day = preset_time
	auto_cycle = auto
	_apply_time_of_day()


func _process(delta: float) -> void:
	if auto_cycle:
		time_of_day = fmod(time_of_day + delta * cycle_speed, 1.0)
		_apply_time_of_day()


func _apply_time_of_day() -> void:
	var angle := (time_of_day - 0.25) * TAU
	var sun_dir := Vector3(cos(angle) * 0.55, sin(angle), 0.38).normalized()
	var active_dir := sun_dir if sun_dir.y >= -0.05 else (-sun_dir).normalized()
	var up_vec := Vector3.FORWARD if absf(active_dir.y) > 0.98 else Vector3.UP
	sun_light.look_at_from_position(Vector3.ZERO, -active_dir, up_vec)

	var elev := sun_dir.y
	var day_f := clampf((elev + 0.1) / 0.45, 0.0, 1.0)
	var sunset_f := clampf(1.0 - absf(elev - 0.08) * 4.0, 0.0, 1.0)

	var sun_col := Color(1.0, 0.97, 0.90).lerp(Color(1.0, 0.62, 0.34), sunset_f)
	var moon_col := Color(0.40, 0.55, 0.85)
	sun_light.light_color = moon_col.lerp(sun_col, day_f)
	sun_light.light_energy = lerpf(0.45, 1.35, day_f)

	env.fog_light_color = Color(0.06, 0.09, 0.18).lerp(Color(0.64, 0.82, 0.96), day_f)
	sky_mat.set_shader_parameter("sun_color", sun_col)
