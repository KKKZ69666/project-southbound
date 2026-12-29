class_name MultiplayerPanel
extends PanelContainer
## Stage 3.3 LAN Wi-Fi Multiplayer UI Panel for MILESTONE 87.
## Supports Host Game (configurable UDP port & max players 2..8), Join Game
## (LAN IP + Port), live connection indicator, connected player list, and Disconnect.

signal closed()
signal session_entered_gameplay()

var _status_lbl: Label
var _ip_input: LineEdit
var _port_input: LineEdit
var _max_players_spin: SpinBox
var _players_list: Label
var _disconnect_btn: Button
var _host_btn: Button
var _join_btn: Button

func _ready() -> void:
	visible = false
	anchor_left = 0.18
	anchor_right = 0.82
	anchor_top = 0.08
	anchor_bottom = 0.92

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.06, 0.07, 0.10, 0.95)
	panel_style.border_color = Color(0.96, 0.76, 0.28, 0.95)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(14)
	panel_style.content_margin_left = 22
	panel_style.content_margin_right = 22
	panel_style.content_margin_top = 18
	panel_style.content_margin_bottom = 18
	add_theme_stylebox_override("panel", panel_style)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)

	var title := Label.new()
	title.text = "MILESTONE 87 — LAN WI-FI MULTIPLAYER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.32))
	vb.add_child(title)

	var lan_info := Label.new()
	lan_info.text = "This Device Wi-Fi IP: %s  •  Protocol: ENet/UDP" % LANSessionManager.get_local_lan_ip()
	lan_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lan_info.add_theme_font_size_override("font_size", 13)
	lan_info.add_theme_color_override("font_color", Color(0.76, 0.88, 0.96))
	vb.add_child(lan_info)

	_status_lbl = Label.new()
	_status_lbl.text = "Status: Offline (Singleplayer)"
	_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", Color(0.86, 0.90, 0.94))
	vb.add_child(_status_lbl)

	# Host & Join inputs
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	vb.add_child(grid)

	var ip_lbl := Label.new()
	ip_lbl.text = "Host LAN IP (for Join):"
	grid.add_child(ip_lbl)
	_ip_input = LineEdit.new()
	_ip_input.placeholder_text = "e.g. 192.168.1.10"
	_ip_input.text = LANSessionManager.get_local_lan_ip()
	_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_ip_input)

	var port_lbl := Label.new()
	port_lbl.text = "UDP Port:"
	grid.add_child(port_lbl)
	_port_input = LineEdit.new()
	_port_input.text = str(NetworkConfig.DEFAULT_PORT)
	_port_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_port_input)

	var max_lbl := Label.new()
	max_lbl.text = "Max Players (Host, 2–8):"
	grid.add_child(max_lbl)
	_max_players_spin = SpinBox.new()
	_max_players_spin.min_value = 2
	_max_players_spin.max_value = NetworkConfig.ABSOLUTE_MAX_PLAYERS
	_max_players_spin.value = NetworkConfig.DEFAULT_MAX_PLAYERS
	grid.add_child(_max_players_spin)

	# Action buttons row
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 10)
	vb.add_child(btn_row)

	_host_btn = _make_button("HOST GAME", Color(0.32, 0.84, 0.52))
	_host_btn.pressed.connect(_on_host_pressed)
	btn_row.add_child(_host_btn)

	_join_btn = _make_button("JOIN GAME", Color(0.32, 0.74, 0.96))
	_join_btn.pressed.connect(_on_join_pressed)
	btn_row.add_child(_join_btn)

	_disconnect_btn = _make_button("DISCONNECT", Color(0.92, 0.36, 0.34))
	_disconnect_btn.visible = false
	_disconnect_btn.pressed.connect(_on_disconnect_pressed)
	btn_row.add_child(_disconnect_btn)

	# Connected players list
	var list_hdr := Label.new()
	list_hdr.text = "Connected Players:"
	list_hdr.add_theme_font_size_override("font_size", 14)
	list_hdr.add_theme_color_override("font_color", Color(0.96, 0.82, 0.44))
	vb.add_child(list_hdr)

	_players_list = Label.new()
	_players_list.text = "• No active LAN session"
	_players_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_players_list.add_theme_font_size_override("font_size", 13)
	vb.add_child(_players_list)

	var close_btn := _make_button("BACK", Color(0.66, 0.70, 0.76))
	close_btn.pressed.connect(func():
		visible = false
		closed.emit()
	)
	vb.add_child(close_btn)

	NetworkManager.connection_status_changed.connect(_on_status_changed)
	NetworkManager.player_list_changed.connect(_refresh_ui)
	NetworkManager.session_started.connect(func(_r):
		_refresh_ui()
		session_entered_gameplay.emit()
	)
	NetworkManager.session_ended.connect(func(_r): _refresh_ui())
	_refresh_ui()

func _make_button(label_text: String, accent: Color) -> Button:
	var b := Button.new()
	b.text = label_text
	b.custom_minimum_size = Vector2(148, 42)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.10, 0.12, 0.16, 0.95)
	st.border_color = accent
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_color_override("font_color", Color(0.96, 0.97, 0.99))
	return b

func _on_host_pressed() -> void:
	var port_val := int(_port_input.text.strip_edges()) if _port_input.text.strip_edges().is_valid_int() else NetworkConfig.DEFAULT_PORT
	var max_p := int(_max_players_spin.value)
	var err := NetworkManager.host_game(port_val, max_p, "RyuDX (Host)", false)
	if err == OK:
		visible = false

func _on_join_pressed() -> void:
	var ip_str := _ip_input.text.strip_edges()
	var port_val := int(_port_input.text.strip_edges()) if _port_input.text.strip_edges().is_valid_int() else -1
	NetworkManager.join_game(ip_str, port_val, "RyuDX Guest")

func _on_disconnect_pressed() -> void:
	NetworkManager.shutdown_session("Disconnected by user")
	_refresh_ui()

func _on_status_changed(status_text: String, is_error: bool) -> void:
	_status_lbl.text = "Status: %s" % status_text
	_status_lbl.add_theme_color_override(
		"font_color",
		Color(1.0, 0.42, 0.38) if is_error else Color(0.46, 0.94, 0.62)
	)
	_refresh_ui()

func _refresh_ui() -> void:
	var active := NetworkManager.is_network_active()
	_disconnect_btn.visible = active
	_host_btn.disabled = active
	_join_btn.disabled = active
	if not active:
		_players_list.text = "• No active LAN session (Offline Singleplayer)"
		return
	var lines: PackedStringArray = []
	for p in NetworkManager.registry.get_all_players():
		var tag := " [HOST]" if bool(p.get("is_host", false)) else ""
		lines.append("• #%d  %s%s" % [int(p["peer_id"]), str(p["display_name"]), tag])
	_players_list.text = "\n".join(lines) if not lines.is_empty() else "• Waiting for roster..."
