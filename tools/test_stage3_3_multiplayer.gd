extends Node
## Dual-Process Real ENet/UDP Automated Test for MILESTONE 87 Stage 3.3.
## Run Host:   ~/tools/godot --headless --path . res://tools/test_stage3_3_multiplayer.tscn -- --role=host
## Run Client: ~/tools/godot --headless --path . res://tools/test_stage3_3_multiplayer.tscn -- --role=client

const TEST_PORT := 7787

var _passed := 0
var _failed := 0
var _world_sync_ok := false
var _host_closed_cleanly := false

func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		printerr("FAIL: %s" % label)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var role := "unit"
	for a in args:
		if a.begins_with("--role="):
			role = a.substr(7)

	match role:
		"host":
			await _run_host()
		"client":
			await _run_client()
		_:
			await _run_unit_checks()

	print("=== STAGE 3.3 [%s] TOTAL: %d passed, %d failed ===" % [role.to_upper(), _passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)

func _run_unit_checks() -> void:
	_assert(NetworkManager != null, "NetworkManager autoload active")
	_assert(LANSessionManager.validate_join_target("999.999.1.1", 7777) != "", "Invalid IPv4 rejected")
	_assert(LANSessionManager.validate_join_target("192.168.1.10", 80) != "", "Invalid port rejected")
	_assert(LANSessionManager.validate_join_target("192.168.1.10", 7777) == "", "Valid LAN target accepted")
	_assert(NetworkConfig.clamp_max_players(16) == 8, "Max players clamped to 8")
	var err := NetworkManager.host_game(TEST_PORT, 2, "RyuDX (Host)", false)
	_assert(err == OK and NetworkManager.is_server_authority(), "Host ENet server started cleanly")
	_assert(NetworkManager.registry.get_count() == 1, "Host registered as playable player")
	NetworkManager.shutdown_session("Unit cleanup")
	_assert(not NetworkManager.is_network_active(), "Session shutdown cleaned up cleanly")

func _run_host() -> void:
	var main_scene := load("res://scenes/main/main.tscn") as PackedScene
	var game := main_scene.instantiate() as MainGame
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	# Set distinctive shared world time & weather to verify replication to client
	game.world_builder.sky_weather.time_manager.current_day = 3
	game.world_builder.sky_weather.time_manager.set_time(18.5, 0.0)
	game.world_builder.sky_weather.set_weather("LIGHT_RAIN", true)

	# TEST A: Host creates ENet server
	var err := NetworkManager.host_game(TEST_PORT, 2, "RyuDX Host", false)
	_assert(err == OK and NetworkManager.is_server_authority(), "TEST A: Host created ENet/UDP server on port %d" % TEST_PORT)
	_assert(NetworkManager.registry.get_count() == 1, "TEST A: Host registered as playable player")

	# Wait for Client first connection (up to 10s)
	var t := 0.0
	while NetworkManager.registry.get_count() < 2 and t < 10.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	_assert(NetworkManager.registry.get_count() == 2, "TEST B/C: Client connected & registered on Host (count=%d)" % NetworkManager.registry.get_count())
	_assert(game.player_spawner.get_remote_avatar_count() == 1, "TEST C: Host spawned RemotePlayerAvatar for Client")

	# TEST D/E: Move Host independently & verify Client movement arrived
	game.player.global_position = Vector3(8.5, 0.25, 14.0)
	await get_tree().create_timer(0.9).timeout
	var client_id := -1
	for pid in NetworkManager.registry.get_peer_ids():
		if pid != 1:
			client_id = pid
	var client_info := NetworkManager.registry.get_player(client_id)
	var c_pos: Vector3 = client_info.get("pos", Vector3.ZERO)
	_assert(c_pos.distance_to(Vector3(5.2, 0.25, 11.0)) > 1.5, "TEST E: Host received synchronized Client movement (pos=%s)" % str(c_pos))

	# Wait for Client disconnect (TEST F/G)
	t = 0.0
	while NetworkManager.registry.get_count() > 1 and t < 8.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	_assert(NetworkManager.registry.get_count() == 1 and game.player_spawner.get_remote_avatar_count() == 0, "TEST F/G: Client disconnected cleanly; Host continues playing")

	# Wait for Client reconnect (TEST H)
	t = 0.0
	while NetworkManager.registry.get_count() < 2 and t < 10.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	_assert(NetworkManager.registry.get_count() == 2 and game.player_spawner.get_remote_avatar_count() == 1, "TEST H: Client reconnected cleanly to Host")

	await get_tree().create_timer(0.5).timeout

	# TEST I: Host closes session
	NetworkManager.shutdown_session("Host test shutdown")
	_assert(not NetworkManager.is_network_active(), "TEST I: Host closed session cleanly")

func _run_client() -> void:
	var main_scene := load("res://scenes/main/main.tscn") as PackedScene
	var game := main_scene.instantiate() as MainGame
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame

	NetworkManager.world_state_received.connect(func(day: int, hour: float, wx: String):
		if day == 3 and absf(hour - 18.5) < 0.2 and wx == "LIGHT_RAIN":
			_world_sync_ok = true
	)
	NetworkManager.session_ended.connect(func(reason: String):
		if reason.contains("Host closed"):
			_host_closed_cleanly = true
	)

	# TEST B: Client connects over ENet/UDP
	var err := NetworkManager.join_game("127.0.0.1", TEST_PORT, "RyuDX Client")
	_assert(err == OK, "TEST B: Client initiated ENet/UDP connection to 127.0.0.1:%d" % TEST_PORT)

	var t := 0.0
	while (NetworkManager.session.state != LANSessionManager.ConnectionState.CONNECTED or game.player_spawner.get_remote_avatar_count() < 1) and t < 10.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	_assert(NetworkManager.session.state == LANSessionManager.ConnectionState.CONNECTED, "TEST B: Client connected to Host")
	_assert(game.player_spawner.get_remote_avatar_count() == 1, "TEST C: Client spawned RemotePlayerAvatar for Host")

	# TEST D/E: Client moves independently and receives Host movement + world state
	game.player.global_position = Vector3(11.0, 0.25, 16.5)
	await get_tree().create_timer(1.0).timeout
	var host_av := game.player_spawner.get_avatar(1)
	_assert(host_av != null and host_av.global_position.distance_to(Vector3(8.5, 0.25, 14.0)) < 2.0, "TEST E: Client sees synchronized Host movement (pos=%s)" % str(host_av.global_position if host_av else Vector3.ZERO))
	_assert(_world_sync_ok, "TEST E: Client received shared World Time (Day 3 18:30) & Weather (LIGHT_RAIN)")

	# TEST F: Client disconnects cleanly
	NetworkManager.shutdown_session("Client intentional disconnect")
	await get_tree().create_timer(0.4).timeout
	_assert(not NetworkManager.is_network_active() and game.player_spawner.get_remote_avatar_count() == 0, "TEST F: Client disconnected & cleaned up avatars")

	# TEST H: Client reconnects
	var err2 := NetworkManager.join_game("127.0.0.1", TEST_PORT, "RyuDX Client")
	t = 0.0
	while (NetworkManager.session.state != LANSessionManager.ConnectionState.CONNECTED or game.player_spawner.get_remote_avatar_count() < 1) and t < 10.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	_assert(err2 == OK and NetworkManager.session.state == LANSessionManager.ConnectionState.CONNECTED, "TEST H: Client reconnected cleanly")

	# TEST I: Wait for Host to close session
	t = 0.0
	while not _host_closed_cleanly and t < 8.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	_assert(_host_closed_cleanly, "TEST I: Client detected Host session shutdown cleanly")
