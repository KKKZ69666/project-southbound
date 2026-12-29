class_name WorldStateManager
extends Node
## Versioned persistent world-state save/load manager for MILESTONE 87 (Extended Stage 2).
## Safely persists in-game day, 24-hour clock time, weather & transition state,
## and player position without corrupting existing saves.

const SAVE_PATH := "user://world_state_v1.cfg"
const SAVE_VERSION := 1

var player: Node3D
var sky_weather: SkyWeatherController
var _autosave_timer: float = 0.0

func bind(p: Node3D, sw: SkyWeatherController) -> void:
	player = p
	sky_weather = sw

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_autosave_timer += delta
	if _autosave_timer >= 45.0:
		_autosave_timer = 0.0
		save_world_state()

func save_world_state(path: String = SAVE_PATH) -> int:
	if not sky_weather or not sky_weather.time_manager or not sky_weather.weather_manager:
		return ERR_UNAVAILABLE
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "save_version", SAVE_VERSION)

	var td := sky_weather.time_manager.get_save_dict()
	cfg.set_value("time", "current_day", td["current_day"])
	cfg.set_value("time", "total_hours", td["total_hours"])

	var wd := sky_weather.weather_manager.get_save_dict()
	cfg.set_value("weather", "current_weather", wd["current_weather"])
	cfg.set_value("weather", "target_weather", wd["target_weather"])
	cfg.set_value("weather", "transition_progress", wd["transition_progress"])
	cfg.set_value("weather", "weather_timer_game_hours", wd["weather_timer_game_hours"])

	if player and is_instance_valid(player):
		cfg.set_value("player", "position", player.global_position)
		if player.has_node("ModelPivot"):
			cfg.set_value("player", "yaw", (player.get_node("ModelPivot") as Node3D).rotation.y)

	return cfg.save(path)

func load_world_state(path: String = SAVE_PATH) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	var ver := int(cfg.get_value("meta", "save_version", 0))
	if ver != SAVE_VERSION:
		return false

	if sky_weather and sky_weather.time_manager:
		sky_weather.time_manager.load_save_dict({
			"current_day": cfg.get_value("time", "current_day", 1),
			"total_hours": cfg.get_value("time", "total_hours", 15.0),
		})
	if sky_weather and sky_weather.weather_manager:
		sky_weather.weather_manager.load_save_dict({
			"current_weather": cfg.get_value("weather", "current_weather", "CLEAR"),
			"target_weather": cfg.get_value("weather", "target_weather", "CLEAR"),
			"transition_progress": cfg.get_value("weather", "transition_progress", 1.0),
			"weather_timer_game_hours": cfg.get_value("weather", "weather_timer_game_hours", 3.5),
		})
	if player and is_instance_valid(player) and cfg.has_section_key("player", "position"):
		var pos: Variant = cfg.get_value("player", "position")
		if pos is Vector3 and absf((pos as Vector3).x) <= TerrainSampler.WORLD_HALF_SIZE and absf((pos as Vector3).z) <= TerrainSampler.WORLD_HALF_SIZE:
			var p3 := pos as Vector3
			var ground_y := TerrainSampler.get_height(p3.x, p3.z)
			player.global_position = Vector3(p3.x, maxf(p3.y, ground_y + 0.15), p3.z)
			if player.has_node("ModelPivot"):
				(player.get_node("ModelPivot") as Node3D).rotation.y = float(cfg.get_value("player", "yaw", PI))
	return true
