extends Node
## Autoload NetworkManager for MILESTONE 87 — Stage 3.3 Local Wi-Fi Multiplayer.
## Uses Godot 4 High-Level Multiplayer API + ENetMultiplayerPeer (UDP).
## Architecture is server-authoritative and dedicated-server ready (host can be
## either a playable listen-server or a headless Linux dedicated server).

signal session_started(role: int)
signal session_ended(reason: String)
signal connection_status_changed(status_text: String, is_error: bool)
signal player_list_changed()
signal peer_joined_session(peer_id: int, info: Dictionary)
signal peer_left_session(peer_id: int)
signal world_state_received(day: int, hour: float, weather_name: String)

var session: LANSessionManager = LANSessionManager.new()
var registry: PlayerRegistry = PlayerRegistry.new()
var snapshot_hz: float = NetworkConfig.DEFAULT_SNAPSHOT_HZ

var _peer: ENetMultiplayerPeer = null
var _connect_timer: float = 0.0
var _is_app_paused: bool = false

## Server-side per-peer rate limiter: peer_id -> {count: int, window_ms: int}
var _rate_limits: Dictionary = {}

## Lightweight bandwidth telemetry (bytes / packets per second)
var packets_sent_per_sec: int = 0
var packets_recv_per_sec: int = 0
var _pkt_sent_acc: int = 0
var _pkt_recv_acc: int = 0
var _bw_timer: float = 0.0

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func _notification(what: int) -> void:
	# Android lifecycle safety: avoid unnecessary background network work when minimized
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_is_app_paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_is_app_paused = false

func _process(delta: float) -> void:
	# Client connection timeout watchdog
	if session.role == LANSessionManager.SessionRole.CLIENT and session.state == LANSessionManager.ConnectionState.CONNECTING:
		_connect_timer += delta
		if _connect_timer >= NetworkConfig.CONNECT_TIMEOUT_SEC:
			_connect_timer = 0.0
			var msg := "Connection timed out (%s:%d). Check Wi-Fi and Host IP." % [session.server_ip, session.port]
			_fail_and_reset(msg)

	# 1-second bandwidth / packet rate rollup
	_bw_timer += delta
	if _bw_timer >= 1.0:
		packets_sent_per_sec = _pkt_sent_acc
		packets_recv_per_sec = _pkt_recv_acc
		_pkt_sent_acc = 0
		_pkt_recv_acc = 0
		_bw_timer = 0.0

func is_network_active() -> bool:
	return _peer != null and session.role != LANSessionManager.SessionRole.OFFLINE

func is_server_authority() -> bool:
	return is_network_active() and multiplayer.is_server()

func is_dedicated_server() -> bool:
	return session.role == LANSessionManager.SessionRole.DEDICATED_SERVER

func is_app_paused() -> bool:
	return _is_app_paused

func get_local_peer_id() -> int:
	return multiplayer.get_unique_id() if is_network_active() else 1

func record_packet_sent() -> void:
	_pkt_sent_acc += 1

func record_packet_recv() -> void:
	_pkt_recv_acc += 1

# ============================================================================
# HOST SESSION (Playable Listen-Server OR Headless Dedicated Server)
# ============================================================================
func host_game(port: int = NetworkConfig.DEFAULT_PORT, max_players: int = NetworkConfig.DEFAULT_MAX_PLAYERS,
		host_name: String = "RyuDX (Host)", dedicated: bool = false) -> Error:
	if not NetworkConfig.is_valid_port(port):
		var err_msg := "Invalid UDP port %d (allowed: %d-%d)." % [port, NetworkConfig.MIN_PORT, NetworkConfig.MAX_PORT]
		session.last_error = err_msg
		connection_status_changed.emit(err_msg, true)
		return ERR_INVALID_PARAMETER

	shutdown_session("Restarting host session")

	var clamped_max := NetworkConfig.clamp_max_players(max_players)
	var enet := ENetMultiplayerPeer.new()
	# ENet max_clients counts remote peers; reserve 1 slot for playable host
	var max_remote_clients := clamped_max if dedicated else maxi(1, clamped_max - 1)
	var err := enet.create_server(port, max_remote_clients)
	if err != OK:
		var msg := "Failed to host on UDP port %d (error %d). Port may be in use." % [port, err]
		session.last_error = msg
		session.state = LANSessionManager.ConnectionState.ERROR
		connection_status_changed.emit(msg, true)
		return err

	_peer = enet
	multiplayer.multiplayer_peer = _peer
	session.role = LANSessionManager.SessionRole.DEDICATED_SERVER if dedicated else LANSessionManager.SessionRole.HOST
	session.state = LANSessionManager.ConnectionState.CONNECTED
	session.port = port
	session.max_players = clamped_max
	session.last_error = ""
	session.local_display_name = host_name
	_rate_limits.clear()

	if not dedicated:
		var info := registry.register_player(1, host_name, true)
		peer_joined_session.emit(1, info)

	player_list_changed.emit()
	connection_status_changed.emit(session.get_status_text(), false)
	session_started.emit(session.role)
	return OK

# ============================================================================
# JOIN SESSION (Client -> Host LAN IPv4:Port)
# ============================================================================
func join_game(ip_str: String, port: int = NetworkConfig.DEFAULT_PORT,
		player_name: String = "RyuDX Guest") -> Error:
	var validation_err := LANSessionManager.validate_join_target(ip_str, port)
	if validation_err != "":
		session.last_error = validation_err
		session.state = LANSessionManager.ConnectionState.ERROR
		connection_status_changed.emit(validation_err, true)
		return ERR_INVALID_PARAMETER

	shutdown_session("Switching to join session")

	var clean_ip := ip_str.strip_edges()
	var enet := ENetMultiplayerPeer.new()
	var err := enet.create_client(clean_ip, port)
	if err != OK:
		var msg := "Unable to start ENet client for %s:%d (error %d)." % [clean_ip, port, err]
		session.last_error = msg
		session.state = LANSessionManager.ConnectionState.ERROR
		connection_status_changed.emit(msg, true)
		return err

	_peer = enet
	multiplayer.multiplayer_peer = _peer
	session.role = LANSessionManager.SessionRole.CLIENT
	session.state = LANSessionManager.ConnectionState.CONNECTING
	session.server_ip = clean_ip
	session.port = port
	session.last_error = ""
	session.local_display_name = player_name
	_connect_timer = 0.0

	connection_status_changed.emit(session.get_status_text(), false)
	return OK

# ============================================================================
# SHUTDOWN / DISCONNECT (Clean Session Cleanup)
# ============================================================================
func shutdown_session(reason: String = "Disconnected") -> void:
	var was_active := is_network_active()
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = null
	registry.clear()
	_rate_limits.clear()
	_connect_timer = 0.0
	session.role = LANSessionManager.SessionRole.OFFLINE
	session.state = LANSessionManager.ConnectionState.DISCONNECTED
	if was_active:
		player_list_changed.emit()
		connection_status_changed.emit(reason, false)
		session_ended.emit(reason)

func _fail_and_reset(error_msg: String) -> void:
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = null
	registry.clear()
	_rate_limits.clear()
	session.role = LANSessionManager.SessionRole.OFFLINE
	session.state = LANSessionManager.ConnectionState.ERROR
	session.last_error = error_msg
	player_list_changed.emit()
	connection_status_changed.emit(error_msg, true)
	session_ended.emit(error_msg)

# ============================================================================
# SERVER-SIDE SECURITY: RATE LIMITING & OWNERSHIP VALIDATION
# ============================================================================
func check_rate_limit(sender_id: int) -> bool:
	var now_ms := Time.get_ticks_msec()
	if not _rate_limits.has(sender_id):
		_rate_limits[sender_id] = {"count": 1, "window_ms": now_ms}
		return true
	var entry: Dictionary = _rate_limits[sender_id]
	if now_ms - int(entry["window_ms"]) >= 1000:
		entry["count"] = 1
		entry["window_ms"] = now_ms
		return true
	entry["count"] = int(entry["count"]) + 1
	return int(entry["count"]) <= NetworkConfig.MAX_CLIENT_PACKETS_PER_SEC

# ============================================================================
# ENET PEER CALLBACKS
# ============================================================================
func _on_peer_connected(peer_id: int) -> void:
	if not is_server_authority():
		return
	# Enforce hard max_players cap server-side
	if registry.get_count() >= session.max_players:
		_rpc_reject_session_full.rpc_id(peer_id, "Session is full (%d/%d players)." % [registry.get_count(), session.max_players])
		if _peer:
			_peer.disconnect_peer(peer_id)
		return
	var info := registry.register_player(peer_id, "Player %d" % (registry.get_count() + 1), false)
	peer_joined_session.emit(peer_id, info)
	player_list_changed.emit()
	# Send full roster to newly joined client, and announce new peer to existing clients
	_rpc_sync_full_roster.rpc_id(peer_id, registry.serialize_all())
	for other_id in registry.get_peer_ids():
		if other_id != 1 and other_id != peer_id:
			_rpc_player_joined.rpc_id(other_id, info)

func _on_peer_disconnected(peer_id: int) -> void:
	_rate_limits.erase(peer_id)
	if registry.unregister_player(peer_id):
		peer_left_session.emit(peer_id)
		player_list_changed.emit()
		if is_server_authority():
			for other_id in registry.get_peer_ids():
				if other_id != 1:
					_rpc_player_left.rpc_id(other_id, peer_id)

func _on_connected_to_server() -> void:
	_connect_timer = 0.0
	session.state = LANSessionManager.ConnectionState.CONNECTED
	session.last_error = ""
	connection_status_changed.emit(session.get_status_text(), false)
	session_started.emit(session.role)
	# Send our preferred display name to the authoritative server
	_rpc_submit_client_hello.rpc_id(1, session.local_display_name)

func _on_connection_failed() -> void:
	_connect_timer = 0.0
	_fail_and_reset("Could not reach host at %s:%d. Verify host is active on the same Wi-Fi." % [session.server_ip, session.port])

func _on_server_disconnected() -> void:
	_connect_timer = 0.0
	shutdown_session("Host closed the LAN session.")

# ============================================================================
# RELIABLE SESSION RPCs (Server-Authoritative)
# ============================================================================
@rpc("any_peer", "reliable")
func _rpc_submit_client_hello(preferred_name: String) -> void:
	if not is_server_authority():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not registry.has_player(sender_id):
		return
	var clean_name := preferred_name.strip_edges().substr(0, 24)
	if clean_name != "":
		var info := registry.get_player(sender_id)
		info["display_name"] = clean_name
		player_list_changed.emit()
		for other_id in registry.get_peer_ids():
			if other_id != 1:
				_rpc_sync_full_roster.rpc_id(other_id, registry.serialize_all())

@rpc("authority", "reliable")
func _rpc_sync_full_roster(serialized_players: Array) -> void:
	for entry in serialized_players:
		if entry is Dictionary:
			var pid := int(entry.get("peer_id", -1))
			var was_known := registry.has_player(pid)
			var info := registry.register_from_dict(entry)
			if not was_known and not info.is_empty():
				peer_joined_session.emit(pid, info)
	player_list_changed.emit()

@rpc("authority", "reliable")
func _rpc_player_joined(info: Dictionary) -> void:
	var pid := int(info.get("peer_id", -1))
	if pid <= 0 or registry.has_player(pid):
		return
	var reg := registry.register_from_dict(info)
	peer_joined_session.emit(pid, reg)
	player_list_changed.emit()

@rpc("authority", "reliable")
func _rpc_player_left(peer_id: int) -> void:
	if registry.unregister_player(peer_id):
		peer_left_session.emit(peer_id)
		player_list_changed.emit()

@rpc("authority", "reliable")
func _rpc_reject_session_full(reason: String) -> void:
	_fail_and_reset(reason)
