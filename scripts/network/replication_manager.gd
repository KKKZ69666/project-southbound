class_name ReplicationManager
extends Node
## Server-authoritative state replication for MILESTONE 87 Stage 3.3.
## - Clients send movement intent at configurable snapshot rate (default 20 Hz, unreliable_ordered).
## - Server validates peer ownership, rate limits, world bounds, and max movement speed.
## - Server broadcasts validated player snapshots to all peers (unreliable_ordered).
## - Server replicates shared WorldTimeManager (60-min day cycle) & WeatherManager state (reliable).
## - Includes future VehicleSyncState extension hooks for Stage 3.4 vehicle replication.

var local_player: PlayerController = null
var spawner: PlayerSpawner = null
var sky_weather: SkyWeatherController = null

var _snapshot_accum: float = 0.0
var _world_sync_accum: float = 0.0

## Future Stage 3.4 Vehicle Replication Registry (reserved hook; not active in Stage 3.3)
var _vehicle_sync_hooks: Dictionary = {} # vehicle_net_id -> Dictionary

func bind_systems(p_player: PlayerController, p_spawner: PlayerSpawner, p_sky: SkyWeatherController) -> void:
	local_player = p_player
	spawner = p_spawner
	sky_weather = p_sky

func _ready() -> void:
	NetworkManager.peer_joined_session.connect(_on_peer_joined_world_sync)

func _physics_process(delta: float) -> void:
	if not NetworkManager.is_network_active() or NetworkManager.is_app_paused():
		return

	var interval := 1.0 / clampf(NetworkManager.snapshot_hz, NetworkConfig.MIN_SNAPSHOT_HZ, NetworkConfig.MAX_SNAPSHOT_HZ)
	_snapshot_accum += delta
	if _snapshot_accum >= interval:
		_snapshot_accum = 0.0
		_tick_player_replication()

	if NetworkManager.is_server_authority():
		_world_sync_accum += delta
		if _world_sync_accum >= NetworkConfig.WORLD_SYNC_INTERVAL_SEC:
			_world_sync_accum = 0.0
			broadcast_world_state()

func _tick_player_replication() -> void:
	if NetworkManager.is_server_authority():
		# Record playable host's own state if not a headless dedicated server
		if not NetworkManager.is_dedicated_server() and local_player and is_instance_valid(local_player):
			_record_host_local_state()
		# Broadcast authoritative snapshot of all players to every connected remote peer
		var snap := _build_snapshot_payload()
		if snap.is_empty():
			return
		for pid in NetworkManager.registry.get_peer_ids():
			if pid != 1:
				_rpc_receive_world_snapshot.rpc_id(pid, snap)
				NetworkManager.record_packet_sent()
	elif NetworkManager.session.state == LANSessionManager.ConnectionState.CONNECTED:
		# Client sends its local movement intent to the authoritative server (peer 1)
		if local_player and is_instance_valid(local_player):
			var rot_y := local_player.model_pivot.rotation.y if local_player.model_pivot else local_player.rotation.y
			var h_spd := Vector2(local_player.velocity.x, local_player.velocity.z).length()
			var sprinting := h_spd > (local_player.jog_speed + 0.6)
			_rpc_submit_client_state.rpc_id(
				1,
				local_player.global_position,
				rot_y,
				h_spd,
				local_player.velocity.y,
				local_player.is_on_floor(),
				local_player.is_crouching,
				sprinting
			)
			NetworkManager.record_packet_sent()

func _record_host_local_state() -> void:
	var info := NetworkManager.registry.get_player(1)
	if info.is_empty():
		return
	var rot_y := local_player.model_pivot.rotation.y if local_player.model_pivot else local_player.rotation.y
	var h_spd := Vector2(local_player.velocity.x, local_player.velocity.z).length()
	info["pos"] = local_player.global_position
	info["rot_y"] = rot_y
	info["speed"] = h_spd
	info["vel_y"] = local_player.velocity.y
	info["on_floor"] = local_player.is_on_floor()
	info["crouching"] = local_player.is_crouching
	info["sprinting"] = h_spd > (local_player.jog_speed + 0.6)
	info["last_packet_ms"] = Time.get_ticks_msec()

func _build_snapshot_payload() -> Array:
	var out: Array = []
	for p in NetworkManager.registry.get_all_players():
		out.append([
			int(p["peer_id"]),
			p["pos"],
			float(p["rot_y"]),
			float(p["speed"]),
			float(p["vel_y"]),
			bool(p["on_floor"]),
			bool(p["crouching"]),
			bool(p["sprinting"]),
		])
	return out

# ============================================================================
# SERVER-AUTHORITATIVE CLIENT INPUT VALIDATION (Unreliable Ordered)
# ============================================================================
@rpc("any_peer", "unreliable_ordered")
func _rpc_submit_client_state(pos: Vector3, rot_y: float, speed: float, vel_y: float,
		on_floor: bool, crouching: bool, sprinting: bool) -> void:
	if not NetworkManager.is_server_authority():
		return
	var sender_id := multiplayer.get_remote_sender_id()
	NetworkManager.record_packet_recv()
	if not NetworkManager.registry.has_player(sender_id):
		return
	if not NetworkManager.check_rate_limit(sender_id):
		return
	if not is_finite(pos.x) or not is_finite(pos.y) or not is_finite(pos.z) or not is_finite(rot_y):
		return

	var info := NetworkManager.registry.get_player(sender_id)
	var prev_pos: Vector3 = info.get("pos", pos)
	var now_ms := Time.get_ticks_msec()
	var dt := maxf(0.05, float(now_ms - int(info.get("last_packet_ms", now_ms))) / 1000.0)

	# Clamp world bounds and validate max plausible displacement (anti-teleport / anti-cheat)
	var clamped_pos := Vector3(
		clampf(pos.x, -NetworkConfig.MAX_WORLD_COORD_ABS, NetworkConfig.MAX_WORLD_COORD_ABS),
		clampf(pos.y, -10.0, 140.0),
		clampf(pos.z, -NetworkConfig.MAX_WORLD_COORD_ABS, NetworkConfig.MAX_WORLD_COORD_ABS)
	)
	var delta_vec := clamped_pos - prev_pos
	var max_step := maxf(NetworkConfig.MAX_TELEPORT_CORRECTION_DIST, NetworkConfig.MAX_MOVE_SPEED_MPS * dt * 1.45)
	if delta_vec.length() > max_step:
		# Reject impossible teleport: clamp step toward requested position & send correction
		clamped_pos = prev_pos + delta_vec.normalized() * max_step
		_rpc_server_correct_position.rpc_id(sender_id, clamped_pos)

	info["pos"] = clamped_pos
	info["rot_y"] = wrapf(rot_y, -PI, PI)
	info["speed"] = clampf(speed, 0.0, NetworkConfig.MAX_MOVE_SPEED_MPS)
	info["vel_y"] = clampf(vel_y, -35.0, 20.0)
	info["on_floor"] = on_floor
	info["crouching"] = crouching
	info["sprinting"] = sprinting
	info["last_packet_ms"] = now_ms

	# Update host's local visual representation of this client
	if spawner:
		var av := spawner.get_avatar(sender_id)
		if av:
			av.apply_network_snapshot(clamped_pos, info["rot_y"], info["speed"], info["vel_y"], on_floor, crouching, sprinting)

@rpc("authority", "unreliable_ordered")
func _rpc_receive_world_snapshot(snapshot: Array) -> void:
	if NetworkManager.is_server_authority():
		return
	NetworkManager.record_packet_recv()
	var local_id := NetworkManager.get_local_peer_id()
	for entry in snapshot:
		if not (entry is Array) or entry.size() < 8:
			continue
		var pid := int(entry[0])
		if pid == local_id:
			continue
		if spawner:
			var av := spawner.get_avatar(pid)
			if av:
				av.apply_network_snapshot(
					entry[1] as Vector3,
					float(entry[2]),
					float(entry[3]),
					float(entry[4]),
					bool(entry[5]),
					bool(entry[6]),
					bool(entry[7])
				)

@rpc("authority", "reliable")
func _rpc_server_correct_position(authoritative_pos: Vector3) -> void:
	if NetworkManager.is_server_authority():
		return
	if local_player and is_instance_valid(local_player):
		local_player.global_position = authoritative_pos

# ============================================================================
# SHARED WORLD STATE SYNCHRONIZATION (Time & Weather — Reliable)
# ============================================================================
func _on_peer_joined_world_sync(peer_id: int, _info: Dictionary) -> void:
	if not NetworkManager.is_server_authority() or peer_id == 1:
		return
	send_world_state_to_peer(peer_id)

func broadcast_world_state() -> void:
	if not NetworkManager.is_server_authority():
		return
	for pid in NetworkManager.registry.get_peer_ids():
		if pid != 1:
			send_world_state_to_peer(pid)

func send_world_state_to_peer(peer_id: int) -> void:
	if not sky_weather or not is_instance_valid(sky_weather):
		return
	var day: int = sky_weather.time_manager.current_day if sky_weather.time_manager else 1
	var hour: float = sky_weather.time_manager.total_hours if sky_weather.time_manager else 15.0
	var weather_name: String = sky_weather.weather_manager.current_weather if sky_weather.weather_manager else sky_weather.current_weather
	_rpc_sync_world_state.rpc_id(peer_id, day, hour, weather_name)
	NetworkManager.record_packet_sent()

@rpc("authority", "reliable")
func _rpc_sync_world_state(day: int, hour: float, weather_name: String) -> void:
	if NetworkManager.is_server_authority():
		return
	NetworkManager.record_packet_recv()
	if sky_weather and is_instance_valid(sky_weather):
		if sky_weather.time_manager:
			sky_weather.time_manager.current_day = day
			sky_weather.time_manager.set_time(hour, 0.0)
		if weather_name != "" and weather_name != sky_weather.current_weather:
			sky_weather.set_weather(weather_name, true)
	NetworkManager.world_state_received.emit(day, hour, weather_name)

# ============================================================================
# FUTURE STAGE 3.4 VEHICLE REPLICATION HOOK (Interface Ready)
# ============================================================================
func register_vehicle_sync_slot(vehicle_net_id: String, vehicle_type: String, owner_peer_id: int = 0) -> void:
	_vehicle_sync_hooks[vehicle_net_id] = {
		"type": vehicle_type,
		"owner_peer_id": owner_peer_id,
		"driver_peer_id": 0,
	}
