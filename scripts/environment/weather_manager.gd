class_name WeatherManager
extends Node
## Centralized 6-state Dynamic Weather System for MILESTONE 87 (Extended Stage 2).
## Supports automatic probability-based scheduling, multi-stage smooth transitions,
## time-of-day & regional weighting, non-destructive surface wetness, and procedural rain audio.

signal weather_changed(current: String, target: String)

const WEATHER_TYPES := [
	"CLEAR",
	"PARTLY_CLOUDY",
	"OVERCAST",
	"FOGGY",
	"LIGHT_RAIN",
	"HEAVY_RAIN",
]

# Environmental parameter profiles per weather state
const PROFILES := {
	"CLEAR":         { "cloud": 0.08, "sun": 1.00, "fog": 0.0000, "rain": 0.00, "wet": 0.00 },
	"PARTLY_CLOUDY": { "cloud": 0.38, "sun": 0.84, "fog": 0.0003, "rain": 0.00, "wet": 0.00 },
	"OVERCAST":      { "cloud": 0.78, "sun": 0.56, "fog": 0.0010, "rain": 0.00, "wet": 0.12 },
	"FOGGY":         { "cloud": 0.65, "sun": 0.52, "fog": 0.0046, "rain": 0.00, "wet": 0.20 },
	"LIGHT_RAIN":    { "cloud": 0.88, "sun": 0.42, "fog": 0.0018, "rain": 0.48, "wet": 0.78 },
	"HEAVY_RAIN":    { "cloud": 0.98, "sun": 0.28, "fog": 0.0032, "rain": 1.00, "wet": 1.00 },
}

# Realistic transition neighbors (never jumps abruptly from CLEAR to HEAVY_RAIN)
const TRANSITIONS := {
	"CLEAR":         ["PARTLY_CLOUDY", "PARTLY_CLOUDY", "FOGGY"],
	"PARTLY_CLOUDY": ["CLEAR", "OVERCAST", "FOGGY"],
	"OVERCAST":      ["PARTLY_CLOUDY", "LIGHT_RAIN", "FOGGY"],
	"FOGGY":         ["PARTLY_CLOUDY", "CLEAR", "OVERCAST"],
	"LIGHT_RAIN":    ["OVERCAST", "HEAVY_RAIN", "PARTLY_CLOUDY"],
	"HEAVY_RAIN":    ["LIGHT_RAIN", "OVERCAST"],
}

var current_weather: String = "CLEAR"
var target_weather: String = "CLEAR"
var previous_weather: String = "CLEAR"
var transition_progress: float = 1.0
var transition_duration_sec: float = 20.0 # Smooth 20-second real-time blend

var auto_weather_enabled: bool = true
var weather_timer_game_hours: float = 3.2 # In-game hours until next automatic weather roll

# Live blended outputs read by SkyWeatherController
var cloud_cover: float = 0.08
var sun_multiplier: float = 1.0
var fog_density_bonus: float = 0.0
var rain_intensity: float = 0.0
var surface_wetness: float = 0.0

var time_manager: WorldTimeManager
var current_region: String = "central_city"

var _rng := RandomNumberGenerator.new()
var _rain_player: AudioStreamPlayer
var _rain_playback: AudioStreamGeneratorPlayback
var _lp_noise: float = 0.0

func _ready() -> void:
	_rng.seed = 87022026
	_setup_rain_audio()
	_recompute_blended_values()

func _setup_rain_audio() -> void:
	_rain_player = AudioStreamPlayer.new()
	_rain_player.name = "RainAudioPlayer"
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.15
	_rain_player.stream = gen
	_rain_player.volume_db = -80.0
	add_child(_rain_player)
	_rain_player.play()
	_rain_playback = _rain_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	step_weather(delta)
	_update_rain_audio()

func step_weather(real_delta: float) -> void:
	# 1. Advance active transition smoothly
	if transition_progress < 1.0:
		transition_progress = minf(1.0, transition_progress + real_delta / maxf(1.0, transition_duration_sec))
		if transition_progress >= 1.0:
			previous_weather = current_weather
			current_weather = target_weather
			weather_changed.emit(current_weather, target_weather)

	# 2. Automatic weather scheduler using WorldTimeManager progression
	if auto_weather_enabled and transition_progress >= 1.0:
		var scale := time_manager.time_scale if time_manager else 1.0
		var dt_hours := real_delta * WorldTimeManager.GAME_HOURS_PER_REAL_SECOND * scale
		weather_timer_game_hours -= dt_hours
		if weather_timer_game_hours <= 0.0:
			_schedule_next_weather()

	_recompute_blended_values()

func _schedule_next_weather() -> void:
	var candidates: Array = TRANSITIONS.get(current_weather, ["CLEAR"])
	var next_w: String = candidates[_rng.randi() % candidates.size()]

	# Time-of-day & regional weather bias
	var h := time_manager.total_hours if time_manager else 12.0
	if h >= 4.5 and h <= 7.5 and (current_region == "coastal" or current_region == "forest_hills"):
		if _rng.randf() < 0.45 and current_weather in ["CLEAR", "PARTLY_CLOUDY", "OVERCAST"]:
			next_w = "FOGGY"
	elif h >= 13.0 and h <= 17.0 and current_weather == "OVERCAST" and _rng.randf() < 0.55:
		next_w = "LIGHT_RAIN"

	transition_to(next_w, 22.0)
	# Realistic persistence: 2.5 to 5.5 in-game hours
	weather_timer_game_hours = _rng.randf_range(2.5, 5.5)

func transition_to(weather_type: String, duration_sec: float = 18.0) -> void:
	var w := _normalize_weather_name(weather_type)
	if w == target_weather and transition_progress >= 1.0:
		return
	if transition_progress < 1.0:
		current_weather = target_weather
	previous_weather = current_weather
	target_weather = w
	transition_duration_sec = maxf(0.1, duration_sec)
	transition_progress = 0.0
	weather_changed.emit(current_weather, target_weather)

func set_weather_instant(weather_type: String) -> void:
	var w := _normalize_weather_name(weather_type)
	previous_weather = current_weather
	current_weather = w
	target_weather = w
	transition_progress = 1.0
	weather_timer_game_hours = _rng.randf_range(3.0, 5.5)
	_recompute_blended_values()
	weather_changed.emit(current_weather, target_weather)

func _normalize_weather_name(raw: String) -> String:
	var u := raw.to_upper().strip_edges().replace(" ", "_")
	match u:
		"CLOUDY":
			return "OVERCAST"
		"RAIN":
			return "LIGHT_RAIN"
		"FOG":
			return "FOGGY"
		_:
			return u if u in WEATHER_TYPES else "CLEAR"

func _recompute_blended_values() -> void:
	var a: Dictionary = PROFILES.get(current_weather, PROFILES["CLEAR"])
	var b: Dictionary = PROFILES.get(target_weather, PROFILES["CLEAR"])
	var t := transition_progress * transition_progress * (3.0 - 2.0 * transition_progress)

	cloud_cover = lerpf(float(a["cloud"]), float(b["cloud"]), t)
	sun_multiplier = lerpf(float(a["sun"]), float(b["sun"]), t)
	fog_density_bonus = lerpf(float(a["fog"]), float(b["fog"]), t)
	rain_intensity = lerpf(float(a["rain"]), float(b["rain"]), t)
	surface_wetness = lerpf(float(a["wet"]), float(b["wet"]), t)

func _update_rain_audio() -> void:
	if not _rain_player or not _rain_playback:
		return
	if rain_intensity < 0.02:
		_rain_player.volume_db = -80.0
		return
	var vol_lin := clampf(rain_intensity * GameSettings.master_volume * 0.45, 0.001, 1.0)
	_rain_player.volume_db = linear_to_db(vol_lin)
	var frames := _rain_playback.get_frames_available()
	var bright := lerpf(0.18, 0.34, rain_intensity)
	for _i in range(mini(frames, 512)):
		var white := _rng.randf_range(-1.0, 1.0)
		_lp_noise = lerpf(_lp_noise, white, bright)
		var s := _lp_noise * 0.35
		_rain_playback.push_frame(Vector2(s, s))

func get_weather_display_name() -> String:
	var w := target_weather if transition_progress > 0.5 else current_weather
	match w:
		"CLEAR": return "Clear"
		"PARTLY_CLOUDY": return "Partly Cloudy"
		"OVERCAST": return "Overcast"
		"FOGGY": return "Foggy"
		"LIGHT_RAIN": return "Light Rain"
		"HEAVY_RAIN": return "Heavy Rain"
	return "Clear"

func get_save_dict() -> Dictionary:
	return {
		"current_weather": current_weather,
		"target_weather": target_weather,
		"transition_progress": transition_progress,
		"weather_timer_game_hours": weather_timer_game_hours,
	}

func load_save_dict(data: Dictionary) -> void:
	current_weather = _normalize_weather_name(str(data.get("current_weather", "CLEAR")))
	target_weather = _normalize_weather_name(str(data.get("target_weather", current_weather)))
	transition_progress = clampf(float(data.get("transition_progress", 1.0)), 0.0, 1.0)
	weather_timer_game_hours = clampf(float(data.get("weather_timer_game_hours", 3.5)), 0.5, 8.0)
	_recompute_blended_values()
	weather_changed.emit(current_weather, target_weather)
