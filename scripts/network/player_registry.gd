class_name PlayerRegistry
extends RefCounted
## Authoritative registry of connected players for MILESTONE 87 LAN Multiplayer.
## Tracks peer IDs, display identities, spawn slots, and last-validated state
## cleanly decoupled from scene-tree visual nodes.

signal player_registered(peer_id: int, info: Dictionary)
signal player_unregistered(peer_id: int)
signal registry_cleared()

var _players: Dictionary = {} # peer_id (int) -> Dictionary
var _next_slot: int = 0

func register_player(peer_id: int, display_name: String = "", is_host: bool = false,
		custom_spawn: Vector3 = Vector3.INF) -> Dictionary:
	if _players.has(peer_id):
		return _players[peer_id]
	var slot := _next_slot
	_next_slot += 1
	var spawn := custom_spawn if custom_spawn != Vector3.INF else NetworkConfig.get_spawn_for_slot(slot)
	var final_name := display_name.strip_edges()
	if final_name == "":
		final_name = "RyuDX (Host)" if is_host else ("Player %d" % (slot + 1))
	var info := {
		"peer_id": peer_id,
		"slot": slot,
		"display_name": final_name,
		"is_host": is_host,
		"accent": NetworkConfig.get_accent_for_slot(slot),
		"pos": spawn,
		"rot_y": PI,
		"speed": 0.0,
		"vel_y": 0.0,
		"on_floor": true,
		"crouching": false,
		"sprinting": false,
		"anim_state": "idle",
		"interacting": false,
		"vehicle_id": "",
		"last_packet_ms": Time.get_ticks_msec(),
	}
	_players[peer_id] = info
	player_registered.emit(peer_id, info)
	return info

func register_from_dict(info: Dictionary) -> Dictionary:
	var pid := int(info.get("peer_id", -1))
	if pid <= 0:
		return {}
	if _players.has(pid):
		_players[pid].merge(info, true)
		return _players[pid]
	_players[pid] = info.duplicate(true)
	player_registered.emit(pid, _players[pid])
	return _players[pid]

func unregister_player(peer_id: int) -> bool:
	if not _players.has(peer_id):
		return false
	_players.erase(peer_id)
	player_unregistered.emit(peer_id)
	return true

func has_player(peer_id: int) -> bool:
	return _players.has(peer_id)

func get_player(peer_id: int) -> Dictionary:
	return _players.get(peer_id, {})

func get_all_players() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pid in _players.keys():
		out.append(_players[pid])
	return out

func get_peer_ids() -> Array[int]:
	var ids: Array[int] = []
	for pid in _players.keys():
		ids.append(int(pid))
	return ids

func get_count() -> int:
	return _players.size()

func serialize_all() -> Array:
	var arr: Array = []
	for pid in _players.keys():
		var p: Dictionary = _players[pid]
		arr.append({
			"peer_id": p["peer_id"],
			"slot": p["slot"],
			"display_name": p["display_name"],
			"is_host": p["is_host"],
			"accent": p["accent"],
			"pos": p["pos"],
			"rot_y": p["rot_y"],
			"anim_state": p["anim_state"],
		})
	return arr

func clear() -> void:
	_players.clear()
	_next_slot = 0
	registry_cleared.emit()
