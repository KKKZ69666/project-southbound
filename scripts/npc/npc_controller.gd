class_name NPCController
extends CharacterBody3D
## Reusable NPC CharacterBody3D with role identity, behavior state machine,
## sidewalk waypoint navigation + obstacle avoidance, distance-based Android culling,
## and contextual player interaction/dialogue.

enum BehaviorState { IDLE, WALKING, TALKING, WORKING, WAITING, REACTING, SITTING }

var npc_id: String = ""
var npc_name: String = "Resident"
var npc_role: String = "civilian"
var body_type: String = "male_avg"
var dialogue_lines: Array[String] = []
var waypoints: Array[Vector3] = []
var home_behavior: BehaviorState = BehaviorState.IDLE
var walk_speed: float = 1.42

var state: BehaviorState = BehaviorState.IDLE
var _wp_index: int = 0
var _state_timer: float = 0.0
var _ai_tick_timer: float = 0.0
var _talk_partner: Node3D = null
var _stuck_timer: float = 0.0
var _last_pos: Vector3 = Vector3.ZERO

var model_pivot: Node3D
var animator: CharacterAnimator
var interactable: Interactable
var _obstacle_ray: RayCast3D

func configure(data: Dictionary) -> void:
	npc_id = str(data.get("id", "npc_0"))
	npc_name = str(data.get("name", "Resident"))
	npc_role = str(data.get("role", "civilian"))
	body_type = str(data.get("body", "male_avg"))
	walk_speed = float(data.get("speed", 1.42))
	home_behavior = data.get("behavior", BehaviorState.IDLE)
	dialogue_lines.clear()
	for line in data.get("dialogue", ["Selamat sore! Simpang 87 is lively today."]):
		dialogue_lines.append(str(line))
	waypoints.clear()
	for wp in data.get("waypoints", []):
		waypoints.append(wp as Vector3)

func _ready() -> void:
	add_to_group("npcs")
	collision_layer = 4 # layer 3: npc
	collision_mask = 1 | 2 | 4 | 16 # world | player | npc | vehicle
	floor_max_angle = deg_to_rad(45.0)
	floor_snap_length = 0.25

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.70
	col.shape = cap
	col.position = Vector3(0.0, 0.85, 0.0)
	add_child(col)

	_obstacle_ray = RayCast3D.new()
	_obstacle_ray.position = Vector3(0.0, 0.9, 0.0)
	_obstacle_ray.target_position = Vector3(0.0, 0.0, 1.35)
	_obstacle_ray.collision_mask = 1 | 16 # world | vehicle
	add_child(_obstacle_ray)

	model_pivot = Node3D.new()
	model_pivot.name = "ModelPivot"
	add_child(model_pivot)

	var path: String = NPCAppearance.MODEL_PATHS.get(body_type, NPCAppearance.MODEL_PATHS["male_avg"])
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed:
			var inst := packed.instantiate() as Node3D
			inst.name = "NPCModel"
			model_pivot.add_child(inst)
			NPCAppearance.apply_variation(inst, body_type, npc_role, npc_id.hash())
			animator = CharacterAnimator.new()
			animator.name = "CharacterAnimator"
			add_child(animator)
			# Desynchronize animation phase & speed jitter so NPCs never move in lockstep
			animator.bind_model(inst, true)

	# Attach contextual Interactable
	interactable = _NPCInteractable.new()
	interactable.npc = self
	interactable.display_name = "%s (%s)" % [npc_name, npc_role.capitalize().replace("_", " ")]
	interactable.action_verb = "Browse Shop -" if npc_role == "shopkeeper" else "Talk to"
	interactable.interact_type = "shop" if npc_role == "shopkeeper" else "talk"
	interactable.interaction_radius = 2.7
	interactable.show_marker = (npc_role in ["mission_contact", "shopkeeper", "mechanic"])
	interactable.marker_offset = Vector3(0.0, 2.05, 0.0)
	add_child(interactable)

	state = BehaviorState.WALKING if waypoints.size() >= 2 else home_behavior
	_state_timer = randf_range(1.5, 4.5)
	_last_pos = global_position
	GameEvents.dialogue_closed.connect(_on_dialogue_closed)

var _cached_player: Node3D
var _lod_tick_accum: float = 0.0

func _physics_process(delta: float) -> void:
	# 3-tier Android Animation LOD & distance-based AI/physics throttling
	if not _cached_player or not is_instance_valid(_cached_player):
		_cached_player = get_tree().get_first_node_in_group("player") as Node3D
	var dist_to_player := global_position.distance_to(_cached_player.global_position) if _cached_player else 0.0
	if animator:
		if dist_to_player > 58.0:
			animator.set_lod_tier(2)
		elif dist_to_player > 28.0:
			animator.set_lod_tier(1)
		else:
			animator.set_lod_tier(0)
	if _obstacle_ray:
		_obstacle_ray.enabled = (dist_to_player <= 30.0)
	if dist_to_player > 75.0:
		return
	if dist_to_player > 32.0:
		_lod_tick_accum += delta
		if _lod_tick_accum < 0.066:
			return
		delta = _lod_tick_accum
		_lod_tick_accum = 0.0

	# Gravity
	var grav := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * 1.5
	if not is_on_floor():
		velocity.y -= grav * delta

	match state:
		BehaviorState.SITTING:
			velocity.x = 0.0
			velocity.z = 0.0
			if animator:
				animator.play_clip("sit_bench", 0.25, 1.0)

		BehaviorState.TALKING:
			velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
			if _talk_partner and is_instance_valid(_talk_partner):
				var to_p := _talk_partner.global_position - global_position
				to_p.y = 0.0
				if to_p.length_squared() > 0.01:
					model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(to_p.x, to_p.z), 8.0 * delta)
			if animator:
				animator.play_clip("talk", 0.2, 1.0)

		BehaviorState.WORKING:
			velocity.x = 0.0
			velocity.z = 0.0
			if animator:
				animator.play_clip("work", 0.2, 1.0)

		BehaviorState.WAITING:
			velocity.x = 0.0
			velocity.z = 0.0
			if animator:
				animator.play_clip("wait_lean", 0.25, 1.0)

		BehaviorState.REACTING:
			velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
			_state_timer -= delta
			if _state_timer <= 0.0:
				state = BehaviorState.WALKING if waypoints.size() >= 2 else home_behavior

		BehaviorState.IDLE:
			velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
			if animator:
				animator.update_locomotion(0.0, is_on_floor(), velocity.y, false, false, false, delta)
			if waypoints.size() >= 2:
				_state_timer -= delta
				if _state_timer <= 0.0:
					state = BehaviorState.WALKING

		BehaviorState.WALKING:
			_process_walking(delta)

	move_and_slide()

func _process_walking(delta: float) -> void:
	if waypoints.size() < 2:
		state = home_behavior
		return
	var target_wp := waypoints[_wp_index]
	var to_wp := target_wp - global_position
	to_wp.y = 0.0
	var dist := to_wp.length()

	if dist < 1.1:
		_wp_index = (_wp_index + 1) % waypoints.size()
		# Brief natural pause occasionally at corners
		if randf() < 0.35:
			state = BehaviorState.IDLE
			_state_timer = randf_range(1.8, 4.2)
			return
		target_wp = waypoints[_wp_index]
		to_wp = target_wp - global_position
		to_wp.y = 0.0

	var dir := to_wp.normalized()
	# Simple local obstacle avoidance steer
	_obstacle_ray.rotation.y = atan2(dir.x, dir.z)
	if _obstacle_ray.is_colliding():
		dir = dir.rotated(Vector3.UP, deg_to_rad(42.0))

	velocity.x = move_toward(velocity.x, dir.x * walk_speed, 6.0 * delta)
	velocity.z = move_toward(velocity.z, dir.z * walk_speed, 6.0 * delta)

	var h_speed := Vector2(velocity.x, velocity.z).length()
	if h_speed > 0.15:
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, atan2(velocity.x, velocity.z), 7.0 * delta)

	# Stuck recovery so NPCs never walk in place indefinitely
	_stuck_timer += delta
	if _stuck_timer >= 2.0:
		if global_position.distance_to(_last_pos) < 0.35:
			_wp_index = (_wp_index + 1) % waypoints.size()
		_last_pos = global_position
		_stuck_timer = 0.0

	if animator:
		animator.update_locomotion(h_speed, is_on_floor(), velocity.y, false, false, false, delta)

func start_conversation(player: Node3D) -> void:
	_talk_partner = player
	state = BehaviorState.TALKING
	if player.has_method("play_action_animation"):
		player.play_action_animation("interact")
	GameEvents.dialogue_requested.emit(npc_name, npc_role.capitalize().replace("_", " "), dialogue_lines)

func _on_dialogue_closed() -> void:
	if state == BehaviorState.TALKING:
		_talk_partner = null
		state = BehaviorState.WALKING if waypoints.size() >= 2 else home_behavior

class _NPCInteractable extends Interactable:
	var npc: NPCController
	func execute(player: Node3D) -> void:
		if npc:
			npc.start_conversation(player)
