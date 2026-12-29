extends Node
## Global settings and graphics presets (Low / Medium / High) for MILESTONE 87.
## Persists user preferences to user://settings.cfg.

signal graphics_preset_changed(preset: String)
signal sensitivity_changed()

const SETTINGS_PATH := "user://settings.cfg"

var graphics_preset: String = "medium" # "low", "medium", "high"
var camera_sensitivity: float = 0.0045
var touch_camera_sensitivity: float = 0.0055
var joystick_sensitivity: float = 1.0
var joystick_deadzone: float = 0.14
var invert_y: bool = false
var master_volume: float = 0.85
var show_fps: bool = false

func _ready() -> void:
	load_settings()
	apply_graphics_preset(graphics_preset)

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		# Default to Medium on Android, High on desktop
		graphics_preset = "medium" if OS.has_feature("android") else "high"
		return
	graphics_preset = str(cfg.get_value("graphics", "preset", graphics_preset))
	camera_sensitivity = float(cfg.get_value("controls", "camera_sensitivity", camera_sensitivity))
	touch_camera_sensitivity = float(cfg.get_value("controls", "touch_camera_sensitivity", touch_camera_sensitivity))
	joystick_sensitivity = float(cfg.get_value("controls", "joystick_sensitivity", joystick_sensitivity))
	joystick_deadzone = float(cfg.get_value("controls", "joystick_deadzone", joystick_deadzone))
	invert_y = bool(cfg.get_value("controls", "invert_y", invert_y))
	master_volume = float(cfg.get_value("audio", "master_volume", master_volume))
	show_fps = bool(cfg.get_value("debug", "show_fps", show_fps))

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "preset", graphics_preset)
	cfg.set_value("controls", "camera_sensitivity", camera_sensitivity)
	cfg.set_value("controls", "touch_camera_sensitivity", touch_camera_sensitivity)
	cfg.set_value("controls", "joystick_sensitivity", joystick_sensitivity)
	cfg.set_value("controls", "joystick_deadzone", joystick_deadzone)
	cfg.set_value("controls", "invert_y", invert_y)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("debug", "show_fps", show_fps)
	cfg.save(SETTINGS_PATH)

func apply_graphics_preset(preset: String) -> void:
	graphics_preset = preset.to_lower()
	var vp := get_viewport()
	if vp:
		match graphics_preset:
			"low":
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.scaling_3d_scale = 0.72
			"medium":
				vp.msaa_3d = Viewport.MSAA_2X
				vp.scaling_3d_scale = 0.88
			"high":
				vp.msaa_3d = Viewport.MSAA_4X
				vp.scaling_3d_scale = 1.0
			"ultra":
				vp.msaa_3d = Viewport.MSAA_4X
				vp.scaling_3d_scale = 1.15
	graphics_preset_changed.emit(graphics_preset)
	save_settings()
