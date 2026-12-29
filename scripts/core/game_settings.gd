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
var dynamic_resolution: bool = false

var _base_render_scale: float = 0.85
var _drs_accum: float = 0.0
var _drs_frames: int = 0
var _drs_active_scale: float = 0.85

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
	dynamic_resolution = bool(cfg.get_value("graphics", "dynamic_resolution", dynamic_resolution))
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
	cfg.set_value("graphics", "dynamic_resolution", dynamic_resolution)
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
				_base_render_scale = 0.72
			"medium":
				vp.msaa_3d = Viewport.MSAA_2X
				_base_render_scale = 0.85
			"high":
				vp.msaa_3d = Viewport.MSAA_2X
				_base_render_scale = 0.96
			"ultra":
				vp.msaa_3d = Viewport.MSAA_4X
				_base_render_scale = 1.0
		_drs_active_scale = _base_render_scale
		vp.scaling_3d_scale = _base_render_scale
	graphics_preset_changed.emit(graphics_preset)
	save_settings()

func set_dynamic_resolution(enabled: bool) -> void:
	dynamic_resolution = enabled
	var vp := get_viewport()
	if vp and not dynamic_resolution:
		_drs_active_scale = _base_render_scale
		vp.scaling_3d_scale = _base_render_scale
	save_settings()

func _process(delta: float) -> void:
	if not dynamic_resolution:
		return
	_drs_accum += delta
	_drs_frames += 1
	if _drs_accum < 1.25:
		return
	var avg_fps := float(_drs_frames) / maxf(0.001, _drs_accum)
	_drs_accum = 0.0
	_drs_frames = 0
	var vp := get_viewport()
	if not vp:
		return
	var min_scale := maxf(0.62, _base_render_scale - 0.22)
	if avg_fps < 27.0 and _drs_active_scale > min_scale:
		_drs_active_scale = maxf(min_scale, _drs_active_scale - 0.05)
		vp.scaling_3d_scale = _drs_active_scale
	elif avg_fps > 34.0 and _drs_active_scale < _base_render_scale:
		_drs_active_scale = minf(_base_render_scale, _drs_active_scale + 0.03)
		vp.scaling_3d_scale = _drs_active_scale
