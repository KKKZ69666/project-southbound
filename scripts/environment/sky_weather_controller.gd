class_name SkyWeatherController
extends Node3D
## Stage 2.2 Coordinated WorldEnvironmentController for MILESTONE 87.
## Integrates:
## - Custom Rayleigh/Mie Atmospheric Scattering Sky Shader + Animated Clouds + Stars
## - Aerial Perspective Fog & Sun Scatter
## - Controlled Bloom (Glow) & ACES Filmic Color Grading
## - Mobile-friendly Global ReflectionProbe + Dynamic Night Streetlamp OmniLights
## - WorldTimeManager (exact 60-min 24h cycle) + 6-State WeatherManager
## - GPU Rain + AmbientParticles (dust, leaves, rain splashes, coastal sea-spray)
## - Velocity-based PostFXController (Motion Blur)

signal time_of_day_changed(hour: float, phase: String)
signal weather_changed(weather: String)

var time_manager: WorldTimeManager
var weather_manager: WeatherManager
var world_env: WorldEnvironment
var sky_mat: ShaderMaterial
var sun_light: DirectionalLight3D
var reflection_probe: ReflectionProbe
var rain_particles: GPUParticles3D
var ambient_particles: AmbientParticles
var post_fx: PostFXController
var ocean_water: OceanWater
var follow_target: Node3D

var _night_street_lights: Array[OmniLight3D] = []

# Backwards-compatible properties
var time_of_day: float = 15.0
var cycle_enabled: bool = true
var current_weather: String = "clear"
var current_phase: String = "day"

var _base_fog_density: float = 0.0010
var _quality_preset: String = "medium"
var _max_rain_amount: int = 280
var _last_wetness: float = -1.0

# Smooth 24-hour keyframe palette: [hour, sky_top, sky_horizon, sun_color, sun_energy, ambient_energy]
const TIME_KEYS := [
	[0.0,  Color(0.02, 0.04, 0.10), Color(0.07, 0.11, 0.20), Color(0.50, 0.64, 0.90), 0.30, 0.24],
	[3.0,  Color(0.02, 0.04, 0.11), Color(0.08, 0.12, 0.21), Color(0.50, 0.64, 0.90), 0.28, 0.23],
	[4.0,  Color(0.04, 0.07, 0.16), Color(0.16, 0.16, 0.28), Color(0.58, 0.64, 0.86), 0.30, 0.25],
	[5.0,  Color(0.10, 0.17, 0.36), Color(0.66, 0.40, 0.32), Color(0.96, 0.64, 0.42), 0.54, 0.32],
	[6.0,  Color(0.16, 0.36, 0.66), Color(0.95, 0.64, 0.40), Color(1.00, 0.80, 0.56), 0.90, 0.40],
	[7.0,  Color(0.14, 0.42, 0.78), Color(0.88, 0.75, 0.56), Color(1.00, 0.92, 0.78), 1.15, 0.46],
	[9.0,  Color(0.11, 0.42, 0.82), Color(0.76, 0.82, 0.88), Color(1.00, 0.96, 0.88), 1.30, 0.50],
	[12.0, Color(0.09, 0.40, 0.84), Color(0.74, 0.84, 0.90), Color(1.00, 0.98, 0.92), 1.38, 0.54],
	[15.0, Color(0.12, 0.38, 0.76), Color(0.88, 0.70, 0.48), Color(1.00, 0.92, 0.74), 1.30, 0.48],
	[17.0, Color(0.18, 0.32, 0.62), Color(0.96, 0.58, 0.32), Color(1.00, 0.74, 0.42), 1.06, 0.42],
	[18.0, Color(0.22, 0.22, 0.48), Color(0.98, 0.44, 0.20), Color(1.00, 0.52, 0.24), 0.78, 0.35],
	[19.0, Color(0.06, 0.09, 0.22), Color(0.24, 0.20, 0.30), Color(0.58, 0.64, 0.88), 0.36, 0.26],
	[21.0, Color(0.03, 0.05, 0.12), Color(0.09, 0.13, 0.23), Color(0.50, 0.64, 0.90), 0.32, 0.25],
	[24.0, Color(0.02, 0.04, 0.10), Color(0.07, 0.11, 0.20), Color(0.50, 0.64, 0.90), 0.30, 0.24],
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
	_setup_reflection_probe()
	_setup_night_street_lights()
	_setup_rain_emitter()

	ambient_particles = AmbientParticles.new()
	ambient_particles.name = "AmbientParticles"
	add_child(ambient_particles)

	post_fx = PostFXController.new()
	post_fx.name = "PostFXController"
	add_child(post_fx)

	GameSettings.graphics_preset_changed.connect(_apply_graphics_preset)
	_apply_graphics_preset(GameSettings.graphics_preset)
	_update_lighting()

func _setup_environment() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	var env := Environment.new()

	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://scripts/environment/atmospheric_sky.gdshader")
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.48
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# ACES Filmic Color Grading (GTA SA Definitive Edition warm vibrancy)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.12

	# Controlled HDR Bloom (halos on sun, streetlights, night windows & lighthouse beacon)
	env.glow_enabled = true
	env.glow_bloom = 0.14
	env.glow_intensity = 0.48
	env.glow_hdr_threshold = 1.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT

	# Atmospheric Distance Fog + Aerial Perspective + Sun Scatter
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.68, 0.58)
	env.fog_density = 0.0010
	env.fog_sky_affect = 0.24
	env.fog_aerial_perspective = 0.52
	env.fog_sun_scatter = 0.32
	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.020
	sun_light.shadow_normal_bias = 1.35
	sun_light.shadow_blur = 1.5
	sun_light.directional_shadow_blend_splits = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 95.0
	add_child(sun_light)

func _setup_reflection_probe() -> void:
	# Single mobile-friendly global ReflectionProbe updated once at startup for metallic/glass sheen
	reflection_probe = ReflectionProbe.new()
	reflection_probe.name = "GlobalReflectionProbe"
	reflection_probe.size = Vector3(1400.0, 260.0, 1400.0)
	reflection_probe.position = Vector3(0.0, 60.0, 0.0)
	reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	reflection_probe.intensity = 0.65
	reflection_probe.box_projection = false
	add_child(reflection_probe)

func _setup_night_street_lights() -> void:
	# Strictly capped (6 warm streetlamp pools) around central landmarks & avenues for Android FPS
	var spots := [
		Vector3(0.0, 6.0, 10.0),      # Bundaran Simpang 87 South
		Vector3(0.0, 6.0, -10.0),     # Bundaran Simpang 87 North
		Vector3(0.0, 6.0, -144.0),    # Downtown Main Intersection
		Vector3(0.0, 6.0, -264.0),    # Financial Roundabout
		Vector3(0.0, 6.0, -340.0),    # Civic Center (City Hall / Mall)
		Vector3(-258.0, 24.5, 204.0), # Coastal Lighthouse Beacon Glow
	]
	for i in range(spots.size()):
		var l := OmniLight3D.new()
		l.name = "NightLampPool_%d" % i
		l.position = spots[i]
		l.light_color = Color(1.0, 0.80, 0.48)
		l.light_energy = 0.0
		l.omni_range = 28.0 if i < 5 else 42.0
		l.omni_attenuation = 1.4
		l.shadow_enabled = false # Non-shadow-casting for Android performance
		l.visible = false
		add_child(l)
		_night_street_lights.append(l)

func _setup_rain_emitter() -> void:
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "RainParticles"
	rain_particles.amount = 280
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
	rmat.albedo_color = Color(0.76, 0.84, 0.92, 0.48)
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
		var pos := follow_target.global_position
		weather_manager.current_region = TerrainSampler.get_region(pos.x, pos.z)
		if rain_particles:
			rain_particles.global_position = pos + Vector3(0.0, 14.0, 0.0)
		if ambient_particles:
			var nf := 1.0 if (time_of_day >= 19.0 or time_of_day < 5.0) else 0.0
			ambient_particles.update_for_context(pos, weather_manager.current_region, weather_manager.rain_intensity, nf)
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
	if not sun_light or not world_env:
		return
	var env := world_env.environment
	match _quality_preset:
		"low":
			sun_light.directional_shadow_max_distance = 48.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun_light.shadow_blur = 0.8
			_base_fog_density = 0.0018
			_max_rain_amount = 120
			env.glow_enabled = false
			env.fog_aerial_perspective = 0.25
			if reflection_probe:
				reflection_probe.visible = false
		"medium":
			sun_light.directional_shadow_max_distance = 95.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_light.shadow_blur = 1.2
			_base_fog_density = 0.0011
			_max_rain_amount = 280
			env.glow_enabled = true
			env.glow_bloom = 0.08
			env.glow_intensity = 0.35
			env.fog_aerial_perspective = 0.45
			if reflection_probe:
				reflection_probe.visible = true
		"high":
			sun_light.directional_shadow_max_distance = 150.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun_light.shadow_blur = 1.6
			_base_fog_density = 0.00090
			_max_rain_amount = 480
			env.glow_enabled = true
			env.glow_bloom = 0.14
			env.glow_intensity = 0.48
			env.fog_aerial_perspective = 0.56
			if reflection_probe:
				reflection_probe.visible = true
		"ultra":
			sun_light.directional_shadow_max_distance = 210.0
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun_light.shadow_blur = 2.0
			_base_fog_density = 0.00075
			_max_rain_amount = 700
			env.glow_enabled = true
			env.glow_bloom = 0.18
			env.glow_intensity = 0.56
			env.fog_aerial_perspective = 0.65
			if reflection_probe:
				reflection_probe.visible = true
	if ocean_water:
		ocean_water.set_quality(_quality_preset)
	if ambient_particles:
		ambient_particles.set_quality(_quality_preset)
	if post_fx:
		post_fx.set_quality(_quality_preset)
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

	var is_night := (h < 5.0 or h >= 19.0)
	if is_night:
		var night_t := fposmod(h - 19.0, 24.0) / 10.0
		var moon_yaw := lerpf(125.0, 165.0, clampf(night_t, 0.0, 1.0))
		sun_light.rotation_degrees = Vector3(-34.0, moon_yaw, 0.0)
	else:
		var day_t := clampf((h - 5.0) / 14.0, 0.0, 1.0)
		var elev := sin(day_t * PI)
		var pitch := -clampf(elev * 66.0 + 7.0, 7.0, 73.0)
		var yaw := lerpf(78.0, -78.0, day_t)
		sun_light.rotation_degrees = Vector3(pitch, yaw, 0.0)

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

	var cloud := weather_manager.cloud_cover if weather_manager else 0.14
	var sun_mul := weather_manager.sun_multiplier if weather_manager else 1.0
	var fog_bonus := weather_manager.fog_density_bonus if weather_manager else 0.0
	var rain_int := weather_manager.rain_intensity if weather_manager else 0.0
	var wetness := weather_manager.surface_wetness if weather_manager else 0.0

	if weather_manager:
		current_weather = weather_manager.current_weather.to_lower()

	var overcast_top := Color(0.28, 0.32, 0.38).lerp(Color(0.05, 0.06, 0.10), night_factor)
	var overcast_hor := Color(0.50, 0.54, 0.58).lerp(Color(0.08, 0.10, 0.16), night_factor)
	top_col = top_col.lerp(overcast_top, cloud * 0.68)
	hor_col = hor_col.lerp(overcast_hor, cloud * 0.72)

	sun_eng = maxf(sun_eng * sun_mul, 0.22 if is_night else 0.32)
	amb_eng = maxf(amb_eng * lerpf(1.0, 0.85, rain_int), 0.28 if is_night else 0.30)

	var fog_col := hor_col.lerp(Color(0.68, 0.66, 0.62).lerp(Color(0.08, 0.10, 0.16), night_factor), 0.25)
	var fog_den := _base_fog_density + fog_bonus

	# Update Atmospheric Scattering Sky Shader uniforms
	var cloud_lit := sun_col.lerp(Color(0.95, 0.94, 0.92), 0.35).lerp(Color(0.14, 0.17, 0.24), night_factor)
	var cloud_shd := hor_col.darkened(0.32).lerp(Color(0.06, 0.08, 0.14), night_factor)
	sky_mat.set_shader_parameter("sky_top_color", Vector3(top_col.r, top_col.g, top_col.b))
	sky_mat.set_shader_parameter("sky_horizon_color", Vector3(hor_col.r, hor_col.g, hor_col.b))
	var gnd := hor_col.darkened(0.68)
	sky_mat.set_shader_parameter("ground_color", Vector3(gnd.r, gnd.g, gnd.b))
	sky_mat.set_shader_parameter("sun_color", Vector3(sun_col.r, sun_col.g, sun_col.b))
	sky_mat.set_shader_parameter("cloud_lit_color", Vector3(cloud_lit.r, cloud_lit.g, cloud_lit.b))
	sky_mat.set_shader_parameter("cloud_shadow_color", Vector3(cloud_shd.r, cloud_shd.g, cloud_shd.b))
	sky_mat.set_shader_parameter("cloud_cover", clampf(cloud + 0.14, 0.12, 1.0))
	sky_mat.set_shader_parameter("night_factor", night_factor)

	sun_light.light_color = sun_col
	sun_light.light_energy = sun_eng
	env.ambient_light_energy = amb_eng
	env.fog_light_color = fog_col
	env.fog_density = fog_den
	env.tonemap_exposure = lerpf(0.96, 0.88, night_factor)

	# Drive dynamic Night Streetlamp OmniLights (disabled on LOW preset)
	var lamps_active := night_factor > 0.15 and _quality_preset != "low"
	for l in _night_street_lights:
		l.visible = lamps_active
		if lamps_active:
			l.light_energy = night_factor * 2.4

	if rain_particles:
		var should_emit := rain_int > 0.05
		rain_particles.emitting = should_emit
		if should_emit:
			var target_amt := maxi(48, int(round(float(_max_rain_amount) * clampf(rain_int, 0.35, 1.0))))
			if absi(rain_particles.amount - target_amt) > 32:
				rain_particles.amount = target_amt

	if absf(wetness - _last_wetness) > 0.015:
		_last_wetness = wetness
		MaterialLibrary.set_surface_wetness(wetness)

	MaterialLibrary.set_night_illumination(night_factor)
	if ocean_water:
		ocean_water.set_sky_tint(hor_col)
