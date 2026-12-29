class_name MobileHUD
extends CanvasLayer
## Complete Android-first HUD for MILESTONE 87:
## - Left multi-touch VirtualJoystick
## - Right multi-touch CameraTouchPad
## - Functional Jump, Sprint (hold), Crouch, Jab, Camera Zoom, Pause, and contextual Interact button
## - Health, Stamina, Status, District banner, Circular MinimapRadar
## - Dialogue overlay, Toast notification banner, Pause & Graphics Settings menu, and Title overlay

var player: Node3D
var camera_rig: Node3D
var sky_weather: SkyWeatherController

var _gameplay_root: Control
var _radar: MinimapRadar
var _district_label: Label
var _clock_label: Label
var _health_bar: ProgressBar
var _stamina_bar: ProgressBar
var _status_label: Label
var _fps_label: Label
var _interact_btn: Button
var _sprint_btn: Button
var _toast_panel: PanelContainer
var _toast_label: Label
var _toast_timer: float = 0.0

var _dialogue_panel: PanelContainer
var _dlg_speaker: Label
var _dlg_role: Label
var _dlg_body: Label
var _dlg_next_btn: Button
var _dlg_lines: Array = []
var _dlg_index: int = 0

var _pause_panel: PanelContainer
var _title_panel: Control

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_connect_events()

func bind_world(p: Node3D, cam: Node3D) -> void:
	player = p
	camera_rig = cam
	if _radar:
		_radar.player = p

func bind_environment(sw: SkyWeatherController) -> void:
	sky_weather = sw
	if sky_weather and sky_weather.time_manager:
		if not sky_weather.time_manager.time_changed.is_connected(_on_world_time_changed):
			sky_weather.time_manager.time_changed.connect(_on_world_time_changed)
	if sky_weather and sky_weather.weather_manager:
		if not sky_weather.weather_manager.weather_changed.is_connected(_on_weather_changed):
			sky_weather.weather_manager.weather_changed.connect(_on_weather_changed)
	_refresh_clock_label()

func _on_world_time_changed(_h: int, _m: int, _d: int) -> void:
	_refresh_clock_label()

func _on_weather_changed(_cur: String, _tgt: String) -> void:
	_refresh_clock_label()

func _refresh_clock_label() -> void:
	if not _clock_label or not sky_weather or not sky_weather.time_manager:
		return
	var tm := sky_weather.time_manager
	var w_txt := sky_weather.weather_manager.get_weather_display_name() if sky_weather.weather_manager else "Clear"
	_clock_label.text = "%s  •  Day %d  •  %s" % [tm.get_formatted_time(), tm.current_day, w_txt]

func _connect_events() -> void:
	GameEvents.player_stats_changed.connect(_on_stats_changed)
	GameEvents.player_state_changed.connect(_on_state_changed)
	GameEvents.district_changed.connect(_on_district_changed)
	GameEvents.interaction_target_changed.connect(_on_interaction_target_changed)
	GameEvents.dialogue_requested.connect(_on_dialogue_requested)
	GameEvents.dialogue_closed.connect(_on_dialogue_closed)
	GameEvents.notification_requested.connect(_on_notification_requested)

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_panel:
			_toast_panel.visible = false
	if _fps_label and _fps_label.visible:
		_fps_label.text = "FPS: %d" % Engine.get_frames_per_second()
	if Input.is_action_just_pressed("pause") and not _title_panel.visible:
		_toggle_pause()

func _make_btn_style(bg: Color, border: Color, radius: int = 16) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _style_action_button(btn: Button, accent: Color, radius: int = 34) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color(0.98, 0.96, 0.92))
	btn.add_theme_stylebox_override("normal", _make_btn_style(Color(0.10, 0.12, 0.16, 0.66), accent, radius))
	btn.add_theme_stylebox_override("hover", _make_btn_style(Color(0.16, 0.19, 0.24, 0.78), accent, radius))
	btn.add_theme_stylebox_override("pressed", _make_btn_style(accent.darkened(0.25), Color.WHITE, radius))

func _build_ui() -> void:
	_gameplay_root = Control.new()
	_gameplay_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_gameplay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_gameplay_root)

	# Right-half Camera Touch Pad (underneath right-side buttons so buttons get priority!)
	var cam_pad := CameraTouchPad.new()
	cam_pad.name = "CameraTouchPad"
	cam_pad.anchor_left = 0.42
	cam_pad.anchor_top = 0.0
	cam_pad.anchor_right = 1.0
	cam_pad.anchor_bottom = 1.0
	_gameplay_root.add_child(cam_pad)

	# Top-Left: Circular Minimap Radar + District Name + 24h World Clock
	var tl := VBoxContainer.new()
	tl.position = Vector2(18, 16)
	tl.add_theme_constant_override("separation", 5)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_root.add_child(tl)

	_radar = MinimapRadar.new()
	tl.add_child(_radar)

	_district_label = Label.new()
	_district_label.text = "Bundaran Simpang 87"
	_district_label.add_theme_font_size_override("font_size", 14)
	_district_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52))
	_district_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.06, 0.9))
	_district_label.add_theme_constant_override("outline_size", 4)
	tl.add_child(_district_label)

	_clock_label = Label.new()
	_clock_label.text = "15:00  •  Day 1  •  Clear"
	_clock_label.add_theme_font_size_override("font_size", 13)
	_clock_label.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98))
	_clock_label.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.07, 0.92))
	_clock_label.add_theme_constant_override("outline_size", 4)
	tl.add_child(_clock_label)

	# Top-Right: RyuDX Health, Stamina, Status + Pause & Cam Zoom buttons
	var tr := VBoxContainer.new()
	tr.anchor_left = 1.0
	tr.anchor_right = 1.0
	tr.offset_left = -265
	tr.offset_right = -18
	tr.offset_top = 16
	tr.offset_bottom = 150
	tr.add_theme_constant_override("separation", 6)
	_gameplay_root.add_child(tr)

	var top_bar := HBoxContainer.new()
	top_bar.alignment = BoxContainer.ALIGNMENT_END
	top_bar.add_theme_constant_override("separation", 8)
	tr.add_child(top_bar)

	var name_lbl := Label.new()
	name_lbl.text = "RYUDX"
	name_lbl.add_theme_font_size_override("font_size", 17)
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.80))
	name_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.96))
	name_lbl.add_theme_constant_override("outline_size", 5)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(name_lbl)

	var cam_btn := HudActionButton.new()
	cam_btn.custom_minimum_size = Vector2(68, 34)
	cam_btn.setup("cam", "", Color(0.42, 0.76, 0.96), false)
	cam_btn.pressed.connect(func(): PlayerInput.trigger_touch_zoom())
	top_bar.add_child(cam_btn)

	var pause_btn := HudActionButton.new()
	pause_btn.custom_minimum_size = Vector2(42, 34)
	pause_btn.setup("pause", "", Color(0.96, 0.78, 0.30), false)
	pause_btn.pressed.connect(_toggle_pause)
	top_bar.add_child(pause_btn)

	_health_bar = _make_stat_bar(Color(0.84, 0.22, 0.22), 100.0)
	tr.add_child(_health_bar)

	_stamina_bar = _make_stat_bar(Color(0.94, 0.72, 0.22), 100.0)
	tr.add_child(_stamina_bar)

	var status_row := HBoxContainer.new()
	tr.add_child(status_row)
	_status_label = Label.new()
	_status_label.text = "Standing"
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", Color(0.94, 0.96, 0.98))
	_status_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	_status_label.add_theme_constant_override("outline_size", 4)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_status_label)

	_fps_label = Label.new()
	_fps_label.visible = GameSettings.show_fps
	_fps_label.add_theme_font_size_override("font_size", 12)
	_fps_label.add_theme_color_override("font_outline_color", Color(0.03, 0.04, 0.06, 0.95))
	_fps_label.add_theme_constant_override("outline_size", 4)
	status_row.add_child(_fps_label)

	# Bottom-Left: Virtual Joystick
	var joy := TouchVirtualJoystick.new()
	joy.name = "VirtualJoystick"
	joy.anchor_left = 0.0
	joy.anchor_top = 1.0
	joy.anchor_right = 0.0
	joy.anchor_bottom = 1.0
	joy.offset_left = 26
	joy.offset_top = -206
	joy.offset_right = 206
	joy.offset_bottom = -26
	_gameplay_root.add_child(joy)

	# Bottom-Center: Context-sensitive Interact Button (hidden when no valid target!)
	_interact_btn = Button.new()
	_interact_btn.name = "InteractButton"
	_interact_btn.visible = false
	_interact_btn.anchor_left = 0.5
	_interact_btn.anchor_right = 0.5
	_interact_btn.anchor_top = 1.0
	_interact_btn.anchor_bottom = 1.0
	_interact_btn.offset_left = -165
	_interact_btn.offset_right = 165
	_interact_btn.offset_top = -94
	_interact_btn.offset_bottom = -38
	_style_action_button(_interact_btn, Color(1.0, 0.80, 0.28), 24)
	_interact_btn.add_theme_font_size_override("font_size", 16)
	_interact_btn.pressed.connect(func(): PlayerInput.trigger_touch_interact())
	_gameplay_root.add_child(_interact_btn)

	# Bottom-Right: Sleek Tactile Action Buttons Cluster (Jump, Sprint, Crouch, Jab) — zero overlap
	var act := Control.new()
	act.anchor_left = 1.0
	act.anchor_top = 1.0
	act.anchor_right = 1.0
	act.anchor_bottom = 1.0
	act.offset_left = -252
	act.offset_top = -232
	act.offset_right = -18
	act.offset_bottom = -18
	act.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_root.add_child(act)

	var jump_btn := HudActionButton.new()
	jump_btn.position = Vector2(142, 124)
	jump_btn.size = Vector2(82, 82)
	jump_btn.setup("jump", "JUMP", Color(0.28, 0.86, 0.54), true)
	jump_btn.pressed.connect(func(): PlayerInput.trigger_touch_jump())
	act.add_child(jump_btn)

	_sprint_btn = HudActionButton.new()
	_sprint_btn.position = Vector2(148, 28)
	_sprint_btn.size = Vector2(74, 74)
	(_sprint_btn as HudActionButton).setup("sprint", "SPRINT", Color(0.98, 0.74, 0.22), true)
	_sprint_btn.button_down.connect(func(): PlayerInput.touch_sprint_held = true)
	_sprint_btn.button_up.connect(func(): PlayerInput.touch_sprint_held = false)
	act.add_child(_sprint_btn)

	var crouch_btn := HudActionButton.new()
	crouch_btn.position = Vector2(44, 134)
	crouch_btn.size = Vector2(74, 74)
	crouch_btn.setup("crouch", "CROUCH", Color(0.42, 0.74, 0.98), true)
	crouch_btn.pressed.connect(func(): PlayerInput.trigger_touch_crouch())
	act.add_child(crouch_btn)

	var jab_btn := HudActionButton.new()
	jab_btn.position = Vector2(50, 44)
	jab_btn.size = Vector2(72, 72)
	jab_btn.setup("jab", "JAB", Color(0.94, 0.34, 0.30), true)
	jab_btn.pressed.connect(func(): PlayerInput.trigger_touch_attack())
	act.add_child(jab_btn)

	# Toast notification banner (Top-Center)
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.anchor_left = 0.5
	_toast_panel.anchor_right = 0.5
	_toast_panel.offset_left = -220
	_toast_panel.offset_right = 220
	_toast_panel.offset_top = 18
	_toast_panel.offset_bottom = 62
	_toast_panel.add_theme_stylebox_override("panel", _make_btn_style(Color(0.08, 0.10, 0.14, 0.86), Color(0.95, 0.78, 0.32), 12))
	_gameplay_root.add_child(_toast_panel)
	_toast_label = Label.new()
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_panel.add_child(_toast_label)

	_build_dialogue_panel()
	_build_pause_panel()
	_build_title_overlay()

func _make_stat_bar(fill_color: Color, val: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = val
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(226, 15)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.07, 0.09, 0.86)
	bg.border_color = Color(0.02, 0.02, 0.03, 0.98)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_color
	fg.border_color = Color(0.02, 0.02, 0.03, 0.95)
	fg.set_border_width_all(2)
	fg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar

func _build_dialogue_panel() -> void:
	_dialogue_panel = PanelContainer.new()
	_dialogue_panel.visible = false
	_dialogue_panel.anchor_left = 0.14
	_dialogue_panel.anchor_right = 0.86
	_dialogue_panel.anchor_top = 1.0
	_dialogue_panel.anchor_bottom = 1.0
	_dialogue_panel.offset_top = -185
	_dialogue_panel.offset_bottom = -22
	_dialogue_panel.add_theme_stylebox_override("panel", _make_btn_style(Color(0.08, 0.09, 0.12, 0.92), Color(0.95, 0.76, 0.30), 14))
	add_child(_dialogue_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_dialogue_panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	_dlg_speaker = Label.new()
	_dlg_speaker.add_theme_font_size_override("font_size", 18)
	_dlg_speaker.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
	hdr.add_child(_dlg_speaker)
	_dlg_role = Label.new()
	_dlg_role.add_theme_font_size_override("font_size", 13)
	_dlg_role.add_theme_color_override("font_color", Color(0.72, 0.78, 0.84))
	_dlg_role.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dlg_role.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hdr.add_child(_dlg_role)

	_dlg_body = Label.new()
	_dlg_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_body.add_theme_font_size_override("font_size", 15)
	_dlg_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_dlg_body)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 10)
	vb.add_child(btn_row)

	var cancel_btn := Button.new()
	cancel_btn.text = "Close"
	_style_action_button(cancel_btn, Color(0.65, 0.68, 0.74), 10)
	cancel_btn.pressed.connect(func(): GameEvents.dialogue_closed.emit())
	btn_row.add_child(cancel_btn)

	_dlg_next_btn = Button.new()
	_dlg_next_btn.text = "Next"
	_style_action_button(_dlg_next_btn, Color(0.95, 0.76, 0.30), 10)
	_dlg_next_btn.pressed.connect(_advance_dialogue)
	btn_row.add_child(_dlg_next_btn)

func _build_pause_panel() -> void:
	_pause_panel = PanelContainer.new()
	_pause_panel.visible = false
	_pause_panel.anchor_left = 0.22
	_pause_panel.anchor_right = 0.78
	_pause_panel.anchor_top = 0.08
	_pause_panel.anchor_bottom = 0.92
	_pause_panel.add_theme_stylebox_override("panel", _make_btn_style(Color(0.07, 0.08, 0.11, 0.94), Color(0.95, 0.76, 0.30), 16))
	add_child(_pause_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_pause_panel.add_child(vb)

	var title := Label.new()
	title.text = "MILESTONE 87 — PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
	vb.add_child(title)

	var gfx_lbl := Label.new()
	gfx_lbl.text = "Graphics Quality (Android Performance)"
	gfx_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(gfx_lbl)

	var gfx_row := HBoxContainer.new()
	gfx_row.alignment = BoxContainer.ALIGNMENT_CENTER
	gfx_row.add_theme_constant_override("separation", 6)
	vb.add_child(gfx_row)
	for p in ["low", "medium", "high", "ultra"]:
		var b := Button.new()
		b.text = p.capitalize()
		b.custom_minimum_size = Vector2(78, 34)
		_style_action_button(b, Color(0.50, 0.74, 0.92), 10)
		b.pressed.connect(func():
			GameSettings.apply_graphics_preset(p)
			_on_notification_requested("Graphics preset: %s" % p.capitalize(), 2.0)
		)
		gfx_row.add_child(b)

	var env_lbl := Label.new()
	env_lbl.text = "Time of Day & Weather"
	env_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(env_lbl)

	var time_row := HBoxContainer.new()
	time_row.alignment = BoxContainer.ALIGNMENT_CENTER
	time_row.add_theme_constant_override("separation", 6)
	vb.add_child(time_row)
	for tp in ["sunrise", "day", "sunset", "night"]:
		var tb := Button.new()
		tb.text = tp.capitalize()
		tb.custom_minimum_size = Vector2(76, 30)
		_style_action_button(tb, Color(0.95, 0.74, 0.34), 10)
		tb.pressed.connect(func():
			if sky_weather:
				sky_weather.set_time_preset(tp)
				_on_notification_requested("Time: %s" % tp.capitalize(), 2.0)
		)
		time_row.add_child(tb)

	var wx_row := HBoxContainer.new()
	wx_row.alignment = BoxContainer.ALIGNMENT_CENTER
	wx_row.add_theme_constant_override("separation", 5)
	vb.add_child(wx_row)
	for wp in [
		["CLEAR", "Clear"],
		["PARTLY_CLOUDY", "Cloudy"],
		["OVERCAST", "Overcast"],
		["FOGGY", "Fog"],
		["LIGHT_RAIN", "Rain"],
		["HEAVY_RAIN", "Storm"],
	]:
		var wb := Button.new()
		wb.text = wp[1]
		wb.custom_minimum_size = Vector2(64, 30)
		_style_action_button(wb, Color(0.58, 0.82, 0.86), 10)
		wb.pressed.connect(func():
			if sky_weather:
				sky_weather.set_weather(wp[0], false)
				_on_notification_requested("Weather transitioning to %s" % wp[1], 2.0)
		)
		wx_row.add_child(wb)

	var sens_lbl := Label.new()
	sens_lbl.text = "Camera Sensitivity"
	sens_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sens_lbl)

	var sens_slider := HSlider.new()
	sens_slider.min_value = 0.002
	sens_slider.max_value = 0.012
	sens_slider.step = 0.0005
	sens_slider.value = GameSettings.touch_camera_sensitivity
	sens_slider.value_changed.connect(func(v: float):
		GameSettings.touch_camera_sensitivity = v
		GameSettings.camera_sensitivity = v * 0.85
		GameSettings.save_settings()
	)
	vb.add_child(sens_slider)

	var fps_chk := CheckButton.new()
	fps_chk.text = "Show FPS Counter"
	fps_chk.button_pressed = GameSettings.show_fps
	fps_chk.toggled.connect(func(on: bool):
		GameSettings.show_fps = on
		_fps_label.visible = on
		GameSettings.save_settings()
	)
	vb.add_child(fps_chk)

	var resume_btn := Button.new()
	resume_btn.text = "Resume Game"
	resume_btn.custom_minimum_size = Vector2(0, 40)
	_style_action_button(resume_btn, Color(0.36, 0.84, 0.52), 12)
	resume_btn.pressed.connect(_toggle_pause)
	vb.add_child(resume_btn)

func _build_title_overlay() -> void:
	_title_panel = ColorRect.new()
	_title_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_panel.color = Color(0.04, 0.04, 0.06, 0.56)
	add_child(_title_panel)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_panel.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(520, 0)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.06, 0.07, 0.09, 0.88)
	card_style.border_color = Color(0.96, 0.76, 0.28, 0.96)
	card_style.border_width_top = 5
	card_style.border_width_bottom = 2
	card_style.border_width_left = 2
	card_style.border_width_right = 2
	card_style.set_corner_radius_all(14)
	card_style.content_margin_left = 34
	card_style.content_margin_right = 34
	card_style.content_margin_top = 28
	card_style.content_margin_bottom = 28
	card_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	card_style.shadow_size = 18
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var k := Label.new()
	k.text = "SIMPANG 87  •  OPEN-WORLD ACTION-ADVENTURE"
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	k.add_theme_font_size_override("font_size", 13)
	k.add_theme_color_override("font_color", Color(0.96, 0.82, 0.48))
	vb.add_child(k)

	var t := Label.new()
	t.text = "MILESTONE 87"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 56)
	t.add_theme_color_override("font_color", Color(1.0, 0.84, 0.30))
	t.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.04, 0.98))
	t.add_theme_constant_override("outline_size", 10)
	vb.add_child(t)

	var sep := ColorRect.new()
	sep.custom_minimum_size = Vector2(220, 2)
	sep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sep.color = Color(0.96, 0.74, 0.24, 0.75)
	vb.add_child(sep)

	var sub := Label.new()
	sub.text = "Starring RyuDX  •  Six Connected Districts  •  24h Dynamic World"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 14)
	sub.add_theme_color_override("font_color", Color(0.90, 0.92, 0.95))
	vb.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	vb.add_child(spacer)

	var play_btn := Button.new()
	play_btn.text = "▶   PLAY AS RYUDX"
	play_btn.custom_minimum_size = Vector2(300, 54)
	play_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_action_button(play_btn, Color(1.0, 0.78, 0.24), 12)
	play_btn.add_theme_font_size_override("font_size", 18)
	play_btn.pressed.connect(func():
		var tw := create_tween()
		tw.tween_property(_title_panel, "modulate:a", 0.0, 0.25)
		tw.tween_callback(func():
			_title_panel.visible = false
			_title_panel.modulate.a = 1.0
		)
		_gameplay_root.visible = true
		PlayerInput.input_locked = false
		_on_notification_requested("Welcome to Simpang 87! Talk to Bang Hendra at the monument.", 4.0)
	)
	vb.add_child(play_btn)

	# Quick Graphics Quality Bar directly on Main Menu
	var q_row := HBoxContainer.new()
	q_row.alignment = BoxContainer.ALIGNMENT_CENTER
	q_row.add_theme_constant_override("separation", 8)
	vb.add_child(q_row)
	for preset in ["low", "medium", "high", "ultra"]:
		var qb := Button.new()
		qb.text = preset.to_upper()
		qb.custom_minimum_size = Vector2(72, 32)
		var is_cur: bool = (GameSettings.graphics_preset.to_lower() == preset)
		_style_action_button(qb, Color(1.0, 0.80, 0.28) if is_cur else Color(0.45, 0.50, 0.58), 8)
		qb.add_theme_font_size_override("font_size", 12)
		qb.pressed.connect(func():
			GameSettings.apply_graphics_preset(preset)
			GameSettings.save_settings()
			_on_notification_requested("Graphics preset: %s" % preset.to_upper(), 1.8)
		)
		q_row.add_child(qb)

	var ver := Label.new()
	ver.text = "MILESTONE 87  •  Android Mobile Renderer"
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 11)
	ver.add_theme_color_override("font_color", Color(0.68, 0.72, 0.78, 0.85))
	vb.add_child(ver)

	_gameplay_root.visible = false
	PlayerInput.input_locked = true

func _toggle_pause() -> void:
	var paused := not get_tree().paused
	get_tree().paused = paused
	_pause_panel.visible = paused
	PlayerInput.input_locked = paused
	GameEvents.pause_toggled.emit(paused)

func _on_stats_changed(hp: float, max_hp: float, stam: float, max_stam: float) -> void:
	if _health_bar:
		_health_bar.max_value = max_hp
		_health_bar.value = hp
	if _stamina_bar:
		_stamina_bar.max_value = max_stam
		_stamina_bar.value = stam

func _on_state_changed(state_label: String) -> void:
	if _status_label:
		_status_label.text = state_label

func _on_district_changed(district_name: String) -> void:
	if _district_label:
		_district_label.text = district_name

func _on_interaction_target_changed(target: Node, prompt_text: String, _verb: String) -> void:
	if not _interact_btn:
		return
	if target == null:
		_interact_btn.visible = false
	else:
		_interact_btn.text = prompt_text
		_interact_btn.visible = true

func _on_dialogue_requested(speaker_name: String, speaker_role: String, lines: Array) -> void:
	_dlg_lines = lines
	_dlg_index = 0
	_dlg_speaker.text = speaker_name
	_dlg_role.text = speaker_role
	_dialogue_panel.visible = true
	PlayerInput.input_locked = true
	_show_dialogue_page()

func _show_dialogue_page() -> void:
	if _dlg_index < _dlg_lines.size():
		_dlg_body.text = str(_dlg_lines[_dlg_index])
		_dlg_next_btn.text = "Next" if _dlg_index < _dlg_lines.size() - 1 else "Done"
	else:
		GameEvents.dialogue_closed.emit()

func _advance_dialogue() -> void:
	_dlg_index += 1
	if _dlg_index >= _dlg_lines.size():
		GameEvents.dialogue_closed.emit()
	else:
		_show_dialogue_page()

func _on_dialogue_closed() -> void:
	_dialogue_panel.visible = false
	if not _pause_panel.visible and not _title_panel.visible:
		PlayerInput.input_locked = false

func _on_notification_requested(msg: String, duration: float) -> void:
	if _toast_panel and _toast_label:
		_toast_label.text = msg
		_toast_panel.visible = true
		_toast_timer = duration
