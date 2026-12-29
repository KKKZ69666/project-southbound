class_name SkyWeatherController
extends Node3D
## Dynamic Day / Sunset / Night lighting + Atmospheric Sky + Modular Weather system
## for MILESTONE 87 (Stage 2). Mobile-optimized for Android.

signal time_of_day_changed(hour: float, phase: String)
signal weather_changed(weather: String)

var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var sun_light: DirectionalLight3D
var rain_particles: GPUParticles3D
var ocean_water: OceanWater
var follow_target: Node3D

# 0.0..24.0 hours; starts at 15.2 (warm GTA-SA golden afternoon)
var time_of_day: float = 15.2
var time_scale: float = 0.04 # ~1 game hour per 25 real minutes (gentle live progression)
var cycle_enabled: bool = true
var current_weather: String = "clear" # "clear", "cloudy", "rain", "foggy"
var current_phase: String = "day"

var _base_fog_density: float = 0.0012
var _quality_preset: String = "medium"

func _ready() -> void:
	_setup_environment()
	_setup_rain_emitter()
	GameSettings.graphics_preset_changed.connect(_apply_graphics_preset)
	_apply_graphics_preset(GameSettings.graphics_preset)
	_update_lighting()

func _setup_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()

	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.14
	sky_mat.sun_angle_max = 20.0
	sky_mat.sun_curve = 0.07
	sky.sky_material = sky_mat

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.94
	env.adjustment_enabled = true
	env.adjustment_brightness = 0.99
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.06
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.68, 0.58)
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.28
	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.025
	sun_light.shadow_normal_bias = 1.2
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 95.0
	add_child(sun_light)

func _setup_rain_emitter() -> void:
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "RainParticles"
	rain_particles.amount = 360
	rain_particles.lifetime = 0.85
	rain_particles.emitting = false
	rain_particles.visibility_aabb = AABB(Vector3(-24, -12, -24), Vector3(48, 28, 48))

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(18.0, 1.5, 18.0)
	proc.direction = Vector3(0.08, -1.0, 0.04)
	proc.spread = 3.0
	proc.initial_velocity_min = 18.0
	proc.initial_velocity_max = 24.0
	proc.gravity = Vector3(0.0, -9.8, 0.0)
	rain_particles.process_material = proc

	var streak := BoxMesh.new()
	streak.size = Vector3(0.02, 0.65, 0.02)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.74, 0.82, 0.90, 0.45)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material = rmat
	rain_particles.draw_pass_1 = streak
	add_child(rain_particles)

func _process(delta: float) -> void:
	if cycle_enabled:
		time_of_day = fmod(time_of_day + delta * time_scale, 24.0)
		_update_lighting()
	if rain_particles and follow_target and is_instance_valid(follow_target):
		rain_particles.global_position = follow_target.global_position + Vector3(0.0, 14.0, 0.0)

func set_time_preset(preset: String) -> void:
	match preset.to_lower():
		"day":
			time_of_day = 14.5
		"sunset":
			time_of_day = 17.65
		"night":
			time_of_day = 22.0
		_:
			time_of_day = 15.2
	_update_lighting()
	time_of_day_changed.emit(time_of_day, current_phase)

func set_weather(mode: String) -> void:
	var m := mode.to_lower()
	if m not in ["clear", "cloudy", "rain", "foggy"]:
		m = "clear"
	current_weather = m
	if rain_particles:
		rain_particles.emitting = (current_weather == "rain")
	MaterialLibrary.set_surface_wetness(0.92 if current_weather == "rain" else 0.0)
	_update_lighting()
	weather_changed.emit(current_weather)

func _apply_graphics_preset(preset: String) -> void:
	_quality_preset = preset.to_lower()
	if not sun_light:
		return
	match _quality_preset:
		"low":
			sun_light.directional_shadow_max_distance = 48.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			_base_fog_density = 0.0020
			if rain_particles:
				rain_particles.amount = 160
		"medium":
			sun_light.directional_shadow_max_distance = 90.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			_base_fog_density = 0.0013
			if rain_particles:
				rain_particles.amount = 320
		"high":
			sun_light.directional_shadow_max_distance = 145.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			_base_fog_density = 0.0010
			if rain_particles:
				rain_particles.amount = 480
		"ultra":
			sun_light.directional_shadow_max_distance = 195.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			_base_fog_density = 0.00085
			if rain_particles:
				rain_particles.amount = 640
	if ocean_water:
		ocean_water.set_quality(_quality_preset)
	_update_lighting()

func _update_lighting() -> void:
	if not world_env or not sun_light or not sky_mat:
		return
	var env := world_env.environment
	var h := time_of_day

	# Compute normalized sun elevation: 6:00 sunrise -> 12:00 zenith -> 18:00 sunset
	var sun_angle := (h - 6.0) / 12.0 * PI
	var sun_elev := sin(sun_angle) # +1 at noon, 0 at 6/18, -1 at midnight

	var is_night := sun_elev < -0.05
	var sunset_factor := 1.0 - clampf(absf(sun_elev - 0.12) / 0.30, 0.0, 1.0)
	var night_factor := clampf((-sun_elev + 0.08) / 0.28, 0.0, 1.0)

	if night_factor > 0.6:
		current_phase = "night"
	elif sunset_factor > 0.45:
		current_phase = "sunset"
	else:
		current_phase = "day"

	# Sun/Moon direction
	if is_night:
		sun_light.rotation_degrees = Vector3(-34.0, 142.0, 0.0)
	else:
		var pitch := -clampf(sun_elev * 62.0 + 10.0, 9.0, 68.0)
		var yaw := lerpf(55.0, -72.0, clampf((h - 6.0) / 12.0, 0.0, 1.0))
		sun_light.rotation_degrees = Vector3(pitch, yaw, 0.0)

	# Base Day -> Sunset -> Night palettes (GTA SA-inspired warm daylight, amber sunset, moonlit indigo night)
	var day_top := Color(0.14, 0.38, 0.72)
	var day_hor := Color(0.84, 0.68, 0.50)
	var set_top := Color(0.24, 0.24, 0.48)
	var set_hor := Color(0.95, 0.48, 0.24)
	var ngt_top := Color(0.03, 0.05, 0.12)
	var ngt_hor := Color(0.09, 0.13, 0.22)

	var top_col := day_top.lerp(set_top, sunset_factor).lerp(ngt_top, night_factor)
	var hor_col := day_hor.lerp(set_hor, sunset_factor).lerp(ngt_hor, night_factor)

	var sun_col := Color(1.0, 0.91, 0.76).lerp(Color(1.0, 0.58, 0.28), sunset_factor).lerp(Color(0.54, 0.66, 0.90), night_factor)
	var sun_eng := lerpf(1.28, 0.95, sunset_factor)
	sun_eng = lerpf(sun_eng, 0.34, night_factor)
	var amb_eng := lerpf(0.46, 0.36, sunset_factor)
	amb_eng = lerpf(amb_eng, 0.24, night_factor)

	var fog_col := hor_col.lerp(Color(0.72, 0.66, 0.58), 0.25)
	var fog_den := _base_fog_density

	# Apply Weather modulation
	match current_weather:
		"cloudy":
			top_col = top_col.lerp(Color(0.36, 0.40, 0.46), 0.55)
			hor_col = hor_col.lerp(Color(0.56, 0.59, 0.63), 0.55)
			sun_eng *= 0.62
			fog_col = hor_col
			fog_den *= 1.65
		"rain":
			top_col = top_col.lerp(Color(0.20, 0.24, 0.30), 0.72)
			hor_col = hor_col.lerp(Color(0.38, 0.42, 0.48), 0.72)
			sun_eng *= 0.42
			amb_eng *= 0.85
			fog_col = hor_col
			fog_den = maxf(fog_den * 2.4, 0.0028)
		"foggy":
			top_col = top_col.lerp(Color(0.64, 0.68, 0.70), 0.55)
			hor_col = hor_col.lerp(Color(0.74, 0.76, 0.78), 0.72)
			sun_eng *= 0.58
			fog_col = hor_col
			fog_den = 0.0052

	sky_mat.sky_top_color = top_col
	sky_mat.sky_horizon_color = hor_col
	sky_mat.ground_horizon_color = hor_col.darkened(0.24)
	sky_mat.ground_bottom_color = hor_col.darkened(0.68)

	sun_light.light_color = sun_col
	sun_light.light_energy = sun_eng
	env.ambient_light_energy = amb_eng
	env.fog_light_color = fog_col
	env.fog_density = fog_den
	env.tonemap_exposure = lerpf(0.94, 0.86, night_factor)

	# Drive glowing streetlights & building windows automatically at dusk/night
	MaterialLibrary.set_night_illumination(maxf(night_factor, sunset_factor * 0.45))
	if ocean_water:
		ocean_water.set_sky_tint(hor_col)
