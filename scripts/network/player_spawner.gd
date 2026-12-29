class_name PlayerSpawner
extends Node3D
## Manages spawning, updating, and despawning RemotePlayerAvatar instances
## for all connected remote peers. Prevents duplicate spawns and cleans up
## safely on peer disconnect or session shutdown.

var _avatars: Dictionary = {} # peer_id (int) -> RemotePlayerAvatar
var _local_player: PlayerController = null

func bind_local_player(player: PlayerController) -> void:
	_local_player = player

func _ready() -> void:
	NetworkManager.peer_joined_session.connect(_on_peer_joined)
	NetworkManager.peer_left_session.connect(_on_peer_left)
	NetworkManager.session_ended.connect(_on_session_ended)
	NetworkManager.player_list_changed.connect(_on_player_list_changed)
	# Sync any peers already registered before this node entered the tree
	for info in NetworkManager.registry.get_all_players():
		_on_peer_joined(int(info.get("peer_id", -1)), info)

func _on_peer_joined(peer_id: int, info: Dictionary) -> void:
	var local_id := NetworkManager.get_local_peer_id()
	if peer_id <= 0 or peer_id == local_id:
		# Place local player at their authoritative assigned spawn slot if just joined as client
		if peer_id == local_id and _local_player and is_instance_valid(_local_player):
			if NetworkManager.session.role == LANSessionManager.SessionRole.CLIENT:
				var assigned_pos: Vector3 = info.get("pos", _local_player.global_position)
				_local_player.global_position = assigned_pos
		return
	if _avatars.has(peer_id):
		return
	var avatar := RemotePlayerAvatar.new()
	var spawn_pos: Vector3 = info.get("pos", NetworkConfig.get_spawn_for_slot(int(info.get("slot", 1))))
	var pname: String = str(info.get("display_name", "Player %d" % peer_id))
	var accent: Color = info.get("accent", NetworkConfig.get_accent_for_slot(int(info.get("slot", 1))))
	avatar.configure(peer_id, pname, accent, spawn_pos)
	add_child(avatar)
	_avatars[peer_id] = avatar

func _on_peer_left(peer_id: int) -> void:
	if not _avatars.has(peer_id):
		return
	var avatar: RemotePlayerAvatar = _avatars[peer_id]
	_avatars.erase(peer_id)
	if is_instance_valid(avatar):
		avatar.queue_free()

func _on_player_list_changed() -> void:
	for pid in _avatars.keys():
		var info := NetworkManager.registry.get_player(int(pid))
		if not info.is_empty():
			var av: RemotePlayerAvatar = _avatars[pid]
			if is_instance_valid(av):
				av.update_display_name(str(info.get("display_name", av.display_name)))

func _on_session_ended(_reason: String) -> void:
	clear_all_avatars()

func get_avatar(peer_id: int) -> RemotePlayerAvatar:
	return _avatars.get(peer_id, null)

func get_remote_avatar_count() -> int:
	return _avatars.size()

func clear_all_avatars() -> void:
	for pid in _avatars.keys():
		var av: RemotePlayerAvatar = _avatars[pid]
		if is_instance_valid(av):
			av.queue_free()
	_avatars.clear()
