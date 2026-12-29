class_name SkyWeatherController
extends Node3D
## Coordinated WorldEnvironmentController for MILESTONE 87 (Extended Stage 2).
## Drives continuous 24-hour sun/moon lighting, sky gradients, shadows, streetlamps/windows,
## fog, rain particles, wet surfaces, and ocean reflections from WorldTimeManager + WeatherManager.

signal time_of_day_changed(hour: float, phase: String)
signal weather_changed(weather: String)

var time_manager: WorldTimeManager
var weather_manager: WeatherManager
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var sun_light: DirectionalLight3D
var rain_particles: GPUParticles3D
var ocean_water: OceanWater
var follow_target: Node3D

# Backwards-compatible properties read by Stage 2 tools
var time_of_day: float = 15.0
var cycle_enabled: bool = true
var current_weather: String = "clear"
var current_phase: String = "day"

var _base_fog_density: float = 0.0011
var _quality_preset: String = "medium"
var _max_rain_amount: int = 320
var _last_wetness: float = -1.0

# Smooth 24-hour keyframe palette table: [hour, sky_top, sky_horizon, sun_color, sun_energy, ambient_energy]
const TIME_KEYS := [
	[0.0,  Color(0.02, 0.04, 0.10), Color(0.07, 0.10, 0.19), Color(0.48, 0.60, 0.86), 0.30, 0.22],
	[3.0,  Color(0.02, 0.04, 0.11), Color(0.08, 0.11, 0.20), Color(0.48, 0.60, 0.86), 0.28, 0.21],
	[4.0,  Color(0.04, 0.07, 0.16), Color(0.16, 0.16, 0.28), Color(0.56, 0.62, 0.84), 0.30, 0.23],
	[5.0,  Color(0.10, 0.16, 0.34), Color(0.62, 0.38, 0.32), Color(0.95, 0.62, 0.42), 0.52, 0.30],
	[6.0,  Color(0.18, 0.34, 0.62), Color(0.92, 0.62, 0.40), Color(1.00, 0.78, 0.56), 0.88, 0.38],
	[7.0,  Color(0.16, 0.40, 0.74), Color(0.86, 0.74, 0.56), Color(1.00, 0.90, 0.76), 1.12, 0.44],
	[9.0,  Color(0.13, 0.42, 0.78), Color(0.76, 0.80, 0.84), Color(1.00, 0.95, 0.86), 1.28, 0.48],
	[12.0, Color(0.11, 0.40, 0.80), Color(0.74, 0.82, 0.88), Color(1.00, 0.97, 0.90), 1.36, 0.52],
	[15.0, Color(0.14, 0.38, 0.72), Color(0.84, 0.69, 0.50), Color(1.00, 0.91, 0.76), 1.28, 0.46],
	[17.0, Color(0.19, 0.32, 0.60), Color(0.94, 0.58, 0.34), Color(1.00, 0.72, 0.44), 1.05, 0.40],
	[18.0, Color(0.22, 0.22, 0.46), Color(0.95, 0.44, 0.22), Color(1.00, 0.52, 0.26), 0.78, 0.34],
	[19.0, Color(0.06, 0.09, 0.22), Color(0.24, 0.20, 0.30), Color(0.58, 0.64, 0.86), 0.36, 0.25],
	[21.0, Color(0.03, 0.05, 0.12), Color(0.09, 0.12, 0.22), Color(0.50, 0.62, 0.88), 0.32, 0.23],
	[24.0, Color(0.02, 0.04, 0.10), Color(0.07, 0.10, 0.19), Color(0.48, 0.60, 0.86), 0.30, 0.22],
]

func _ready() -> void:
	time_manager = WorldTimeManager.new()
	time_manager.name = "WorldTimeManager"
	add_child(time_manager)

	weather_manager = WeatherManager.new()
	weather_manager.name = "WeatherManager"
	weather_manager.time_manager = time_manager
	add_child(weather_manager)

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
	sky_mat.sky_curve = 0.15
	sky_mat.sun_angle_max = 18.0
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
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.26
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
	rain_particles.amount = 320
	rain_particles.lifetime = 0.85
	rain_particles.emitting = false
	rain_particles.visibility_aabb = AABB(Vector3(-24, -12, -24), Vector3(48, 28, 48))

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(18.0, 1.5, 18.0)
	proc.direction = Vector3(0.08, -1.0, 0.04)
	proc.spread = 3.0
	proc.initial_velocity_min = 18.0
	proc.initial_velocity_max = 26.0
	proc.gravity = Vector3(0.0, -9.8, 0.0)
	rain_particles.process_material = proc

	var streak := BoxMesh.new()
	streak.size = Vector3(0.02, 0.65, 0.02)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.74, 0.82, 0.90, 0.48)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material = rmat
	rain_particles.draw_pass_1 = streak
	add_child(rain_particles)

func _process(_delta: float) -> void:
	if time_manager:
		time_manager.set_paused(not cycle_enabled)
		time_of_day = time_manager.total_hours
	if weather_manager and follow_target and is_instance_valid(follow_target):
		weather_manager.current_region = TerrainSampler.get_region(follow_target.global_position.x, follow_target.global_position.z)
		if rain_particles:
			rain_particles.global_position = follow_target.global_position + Vector3(0.0, 14.0, 0.0)
	_update_lighting()

func set_time_preset(preset: String) -> void:
	if not time_manager:
		return
	match preset.to_lower():
		"sunrise":
			time_manager.set_time(5.8, 0.0)
		"day":
			time_manager.set_time(14.5, 0.0)
		"sunset":
			time_manager.set_time(17.7, 0.0)
		"night":
			time_manager.set_time(22.0, 0.0)
		_:
			time_manager.set_time(15.0, 0.0)
	time_of_day = time_manager.total_hours
	_update_lighting()
	time_of_day_changed.emit(time_of_day, current_phase)

func set_weather(mode: String, instant: bool = true) -> void:
	if not weather_manager:
		return
	if instant:
		weather_manager.set_weather_instant(mode)
	else:
		weather_manager.transition_to(mode, 18.0)
	current_weather = weather_manager.current_weather.to_lower()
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
			_base_fog_density = 0.0019
			_max_rain_amount = 120
		"medium":
			sun_light.directional_shadow_max_distance = 90.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			_base_fog_density = 0.0012
			_max_rain_amount = 280
		"high":
			sun_light.directional_shadow_max_distance = 145.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			_base_fog_density = 0.00095
			_max_rain_amount = 480
		"ultra":
			sun_light.directional_shadow_max_distance = 195.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			_base_fog_density = 0.00080
			_max_rain_amount = 700
	if ocean_water:
		ocean_water.set_quality(_quality_preset)
	_update_lighting()

func _sample_time_palette(h: float) -> Array:
	var hr := fposmod(h, 24.0)
	for i in range(TIME_KEYS.size() - 1):
		var k0: Array = TIME_KEYS[i]
		var k1: Array = TIME_KEYS[i + 1]
		var h0: float = float(k0[0])
		var h1: float = float(k1[0])
		if hr >= h0 and hr <= h1:
			var t := clampf((hr - h0) / maxf(0.001, h1 - h0), 0.0, 1.0)
			# Smoothstep for silky continuous transitions
			t = t * t * (3.0 - 2.0 * t)
			return [
				(k0[1] as Color).lerp(k1[1] as Color, t),
				(k0[2] as Color).lerp(k1[2] as Color, t),
				(k0[3] as Color).lerp(k1[3] as Color, t),
				lerpf(float(k0[4]), float(k1[4]), t),
				lerpf(float(k0[5]), float(k1[5]), t),
			]
	return [TIME_KEYS[0][1], TIME_KEYS[0][2], TIME_KEYS[0][3], TIME_KEYS[0][4], TIME_KEYS[0][5]]

func _update_lighting() -> void:
	if not world_env or not sun_light or not sky_mat:
		return
	var env := world_env.environment
	var h := time_manager.total_hours if time_manager else time_of_day
	time_of_day = h

	var pal := _sample_time_palette(h)
	var top_col: Color = pal[0]
	var hor_col: Color = pal[1]
	var sun_col: Color = pal[2]
	var sun_eng: float = float(pal[3])
	var amb_eng: float = float(pal[4])

	# Smooth directional sun/moon movement across the sky
	var is_night := (h < 5.0 or h >= 19.0)
	if is_night:
		# Subtle moon arc across night sky (stable shadow direction, no sudden flips)
		var night_t := fposmod(h - 19.0, 24.0) / 10.0
		var moon_yaw := lerpf(125.0, 165.0, clampf(night_t, 0.0, 1.0))
		sun_light.rotation_degrees = Vector3(-34.0, moon_yaw, 0.0)
	else:
		var day_t := clampf((h - 5.0) / 14.0, 0.0, 1.0) # 0 at 05:00 -> 0.5 at 12:00 -> 1.0 at 19:00
		var elev := sin(day_t * PI)
		var pitch := -clampf(elev * 66.0 + 7.0, 7.0, 73.0)
		var yaw := lerpf(78.0, -78.0, day_t)
		sun_light.rotation_degrees = Vector3(pitch, yaw, 0.0)

	# Compute night/dusk factor for streetlamps & glowing building windows
	var night_factor := 0.0
	if h >= 19.0 or h < 5.0:
		night_factor = 1.0
	elif h >= 17.5:
		night_factor = clampf((h - 17.5) / 1.5, 0.0, 1.0)
	elif h >= 5.0 and h < 6.5:
		night_factor = 1.0 - clampf((h - 5.0) / 1.5, 0.0, 1.0)

	if night_factor > 0.65:
		current_phase = "night"
	elif (h >= 17.0 and h < 19.0) or (h >= 5.0 and h < 6.5):
		current_phase = "sunset"
	else:
		current_phase = "day"

	# Coordinate WeatherManager outputs with Time-of-Day lighting
	var cloud := weather_manager.cloud_cover if weather_manager else 0.08
	var sun_mul := weather_manager.sun_multiplier if weather_manager else 1.0
	var fog_bonus := weather_manager.fog_density_bonus if weather_manager else 0.0
	var rain_int := weather_manager.rain_intensity if weather_manager else 0.0
	var wetness := weather_manager.surface_wetness if weather_manager else 0.0

	if weather_manager:
		current_weather = weather_manager.current_weather.to_lower()

	# Desaturate & cool sky gradually with cloud cover (keeping night dark, not gray-bright)
	var overcast_top := Color(0.28, 0.32, 0.38).lerp(Color(0.05, 0.06, 0.10), night_factor)
	var overcast_hor := Color(0.50, 0.54, 0.58).lerp(Color(0.08, 0.10, 0.16), night_factor)
	top_col = top_col.lerp(overcast_top, cloud * 0.72)
	hor_col = hor_col.lerp(overcast_hor, cloud * 0.75)

	sun_eng = maxf(sun_eng * sun_mul, 0.22 if is_night else 0.32)
	amb_eng = maxf(amb_eng * lerpf(1.0, 0.85, rain_int), 0.28 if is_night else 0.30)

	var fog_col := hor_col.lerp(Color(0.68, 0.66, 0.62).lerp(Color(0.08, 0.10, 0.16), night_factor), 0.25)
	var fog_den := _base_fog_density + fog_bonus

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

	# Drive rain particles proportionally to rain_intensity & graphics preset
	if rain_particles:
		var should_emit := rain_int > 0.05
		rain_particles.emitting = should_emit
		if should_emit:
			var target_amt := maxi(48, int(round(float(_max_rain_amount) * clampf(rain_int, 0.35, 1.0))))
			if absi(rain_particles.amount - target_amt) > 32:
				rain_particles.amount = target_amt

	# Non-destructive shared material updates (only when wetness changes meaningfully)
	if absf(wetness - _last_wetness) > 0.015:
		_last_wetness = wetness
		MaterialLibrary.set_surface_wetness(wetness)

	MaterialLibrary.set_night_illumination(night_factor)
	if ocean_water:
		ocean_water.set_sky_tint(hor_col)
