class_name PlayerController
extends CharacterBody3D
## Third-person playable character controller for RyuDX in MILESTONE 87.
## Connected to the 14-state CharacterAnimator with smooth speed-adaptive turning,
## procedural run/sprint turn-lean banking, combat guard/jab/stagger, crouch with
## ceiling check, jump/land recovery, and RHD vehicle enter/steer/exit.

const RYUDX_MODEL_PATH := "res://assets/characters/ryudx/ryudx.glb"

@export var walk_speed: float = 1.60
@export var jog_speed: float = 3.55
@export var sprint_speed: float = 6.15
@export var crouch_speed: float = 1.18
@export var acceleration: float = 11.0
@export var deceleration: float = 14.0
@export var air_acceleration: float = 3.5
@export var jump_velocity: float = 6.3
@export var gravity_scale: float = 1.6

var max_health: float = 100.0
var health: float = 100.0
var max_stamina: float = 100.0
var stamina: float = 100.0

var is_crouching: bool = false
var is_in_vehicle: bool = false
var _current_vehicle: Node3D = null
var _was_on_floor: bool = true
var _air_time: float = 0.0
var _last_state_label: String = "Standing"
var _stats_dirty: bool = true
var _bank_roll: float = 0.0

var camera_rig: Node3D
var model_pivot: Node3D
var animator: CharacterAnimator
var interaction_manager: InteractionManager
var _col_shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _stand_check_ray: RayCast3D

func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1 | 4 | 16
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.25

	_setup_collision()
	_setup_model()
	_setup_subsystems()
	_emit_stats()

func _setup_collision() -> void:
	_col_shape = CollisionShape3D.new()
	_col_shape.name = "BodyCollider"
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.30
	_capsule.height = 1.72
	_col_shape.shape = _capsule
	_col_shape.position = Vector3(0.0, 0.86, 0.0)
	add_child(_col_shape)

	_stand_check_ray = RayCast3D.new()
	_stand_check_ray.name = "CeilingCheck"
	_stand_check_ray.position = Vector3(0.0, 0.9, 0.0)
	_stand_check_ray.target_position = Vector3(0.0, 0.95, 0.0)
	_stand_check_ray.collision_mask = 1
	add_child(_stand_check_ray)

func _setup_model() -> void:
	model_pivot = Node3D.new()
	model_pivot.name = "ModelPivot"
	add_child(model_pivot)

	if ResourceLoader.exists(RYUDX_MODEL_PATH):
		var packed := load(RYUDX_MODEL_PATH) as PackedScene
		if packed:
			var inst := packed.instantiate()
			inst.name = "RyuDXModel"
			model_pivot.add_child(inst)
			_configure_meshes(inst)
	else:
		push_error("PlayerController: RyuDX GLB missing at %s" % RYUDX_MODEL_PATH)

func _configure_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mi.mesh:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				if mat is BaseMaterial3D:
					var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					var mname := bm.resource_name.to_lower()
					if mname.contains("casualsuit") or mname.contains("cloth") or mname.contains("shirt"):
						bm.roughness = 0.86
						bm.metallic = 0.0
						bm.specular = 0.24
					elif mname.contains("body"):
						bm.roughness = 0.66
						bm.metallic = 0.0
						bm.specular = 0.34
					elif mname.contains("shoe"):
						bm.roughness = 0.56
						bm.metallic = 0.04
						bm.specular = 0.42
					elif mname.contains("short") or mname.contains("eyebrow"):
						bm.roughness = 0.78
						bm.metallic = 0.0
						bm.specular = 0.26
					mi.set_surface_override_material(s, bm)
	for c in node.get_children():
		_configure_meshes(c)

func _setup_subsystems() -> void:
	animator = CharacterAnimator.new()
	animator.name = "CharacterAnimator"
	add_child(animator)
	if model_pivot.get_child_count() > 0:
		animator.bind_model(model_pivot.get_child(0), false)

	interaction_manager = InteractionManager.new()
	interaction_manager.name = "InteractionManager"
	add_child(interaction_manager)

func _physics_process(delta: float) -> void:
	if is_in_vehicle:
		velocity = Vector3.ZERO
		var steer_in := PlayerInput.get_vehicle_steer()
		animator.update_locomotion(0.0, true, 0.0, false, false, true, delta, steer_in)
		_regen_stamina(delta, 18.0)
		if PlayerInput.consume_exit_vehicle_pressed() or PlayerInput.consume_interact_pressed():
			if _current_vehicle is VehicleBase and (_current_vehicle as VehicleBase).interactable:
				(_current_vehicle as VehicleBase).interactable.execute(self)
			elif _current_vehicle and _current_vehicle.has_method("execute"):
				_current_vehicle.execute(self)
		return

	# Gravity
	var grav := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * gravity_scale
	if not is_on_floor():
		velocity.y -= grav * delta
		_air_time += delta
	else:
		_air_time = 0.0

	# Crouch toggle with ceiling check
	if PlayerInput.consume_crouch_toggled():
		if is_crouching:
			if not _stand_check_ray.is_colliding():
				_set_crouching(false)
		else:
			_set_crouching(true)

	# Non-graphic melee jab -> combat guard stance
	if PlayerInput.consume_attack_pressed() and is_on_floor() and not is_crouching:
		animator.trigger_combat("punch", 2.2)

	# Camera-relative movement direction
	var move_in := PlayerInput.get_move_vector()
	var input_mag := move_in.length()
	var cam_yaw: float = float(camera_rig.get_yaw()) if (camera_rig and camera_rig.has_method("get_yaw")) else 0.0
	var cam_basis := Basis(Vector3.UP, cam_yaw)
	var wish_dir := (cam_basis * Vector3(move_in.x, 0.0, move_in.y))
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 0.0001:
		wish_dir = wish_dir.normalized()

	var wants_sprint := PlayerInput.is_sprint_held() and input_mag > 0.55 and not is_crouching and stamina > 4.0
	var target_speed := 0.0
	if input_mag > 0.05:
		if is_crouching:
			target_speed = crouch_speed * input_mag
		elif wants_sprint:
			target_speed = sprint_speed
		elif input_mag < 0.50:
			target_speed = walk_speed * (input_mag / 0.50)
		else:
			target_speed = lerpf(walk_speed, jog_speed, (input_mag - 0.50) / 0.50)

	if wants_sprint and is_on_floor():
		stamina = maxf(0.0, stamina - 16.0 * delta)
		_stats_dirty = true
	else:
		_regen_stamina(delta, 14.0 if input_mag < 0.1 else 8.0)

	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var target_horiz := wish_dir * target_speed
	var accel := (acceleration if target_speed > 0.05 else deceleration) if is_on_floor() else air_acceleration
	horiz = horiz.move_toward(target_horiz, accel * delta)
	velocity.x = horiz.x
	velocity.z = horiz.z

	# Jump
	if PlayerInput.consume_jump_pressed() and is_on_floor():
		if is_crouching:
			if not _stand_check_ray.is_colliding():
				_set_crouching(false)
		else:
			velocity.y = jump_velocity
			animator.play_one_shot("jump_start", 0.07, CharacterAnimator.AnimState.JUMP, 1.0)

	move_and_slide()

	# Landing recovery animation after real airtime (immediately blends into run if moving)
	var h_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and not _was_on_floor and velocity.y <= 0.1:
		if h_speed < 1.2:
			animator.play_one_shot("land", 0.08, CharacterAnimator.AnimState.LAND, 0.85)
	_was_on_floor = is_on_floor()

	# Smooth speed-adaptive turning (stays upright with zero sideways tilt/sway)
	if wish_dir.length_squared() > 0.01:
		var target_yaw := atan2(wish_dir.x, wish_dir.z)
		var turn_rate := 12.0 if h_speed < 1.8 else (9.5 if h_speed < 4.5 else 8.0)
		var turn_alpha := 1.0 - exp(-turn_rate * delta)
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, target_yaw, turn_alpha)
	model_pivot.rotation.z = 0.0

	animator.update_locomotion(h_speed, is_on_floor(), velocity.y, is_crouching, wants_sprint, false, delta)

	# Sync HUD status badge directly from state machine
	var state_label := _state_to_label(animator.state)
	if state_label != _last_state_label:
		_last_state_label = state_label
		GameEvents.player_state_changed.emit(state_label)

	if _stats_dirty:
		_emit_stats()

func _state_to_label(s: CharacterAnimator.AnimState) -> String:
	match s:
		CharacterAnimator.AnimState.WALK: return "Walking"
		CharacterAnimator.AnimState.RUN: return "Running"
		CharacterAnimator.AnimState.SPRINT: return "Sprinting"
		CharacterAnimator.AnimState.JUMP, CharacterAnimator.AnimState.FALL: return "Airborne"
		CharacterAnimator.AnimState.LAND: return "Landing"
		CharacterAnimator.AnimState.CROUCH, CharacterAnimator.AnimState.CROUCH_WALK: return "Crouching"
		CharacterAnimator.AnimState.COMBAT: return "Combat"
		CharacterAnimator.AnimState.VEHICLE_ENTER, CharacterAnimator.AnimState.VEHICLE_IDLE, CharacterAnimator.AnimState.VEHICLE_EXIT: return "In Vehicle"
		_: return "Standing"

func _set_crouching(crouch: bool) -> void:
	if is_crouching == crouch:
		return
	is_crouching = crouch
	if is_crouching:
		_capsule.height = 1.15
		_col_shape.position.y = 0.575
		animator.play_one_shot("crouch_down", 0.10, CharacterAnimator.AnimState.CROUCH, 0.50)
	else:
		_capsule.height = 1.72
		_col_shape.position.y = 0.86
		animator.play_one_shot("stand_up", 0.10, CharacterAnimator.AnimState.IDLE, 0.50)

func _regen_stamina(delta: float, rate: float) -> void:
	if stamina < max_stamina:
		stamina = minf(max_stamina, stamina + rate * delta)
		_stats_dirty = true

func _emit_stats() -> void:
	_stats_dirty = false
	GameEvents.player_stats_changed.emit(health, max_health, stamina, max_stamina)

func play_action_animation(clip_name: String) -> void:
	if animator:
		animator.play_one_shot(clip_name, 0.12, CharacterAnimator.AnimState.INTERACTION, 0.55)

func heal(amount: float) -> void:
	health = clampf(health + amount, 0.0, max_health)
	_emit_stats()

func restore_stamina(amount: float) -> void:
	stamina = clampf(stamina + amount, 0.0, max_stamina)
	_emit_stats()

func take_damage(amount: float, heavy: bool = false) -> void:
	health = clampf(health - amount, 0.0, max_health)
	animator.trigger_combat("stagger" if heavy else "hit_react", 1.5)
	_emit_stats()

func enter_vehicle(veh: Node3D, seat_xform: Transform3D) -> void:
	is_in_vehicle = true
	_current_vehicle = veh
	is_crouching = false
	_col_shape.disabled = true
	global_transform = seat_xform
	model_pivot.rotation = Vector3.ZERO
	_bank_roll = 0.0
	animator.trigger_vehicle_enter()
	if camera_rig and camera_rig.has_method("set_vehicle_mode") and veh is VehicleBase:
		camera_rig.set_vehicle_mode(veh as VehicleBase)
	var is_moto := (veh is VehicleBase and (veh as VehicleBase).category == "motorcycle")
	GameEvents.player_state_changed.emit("Riding" if is_moto else "Driving")

func exit_vehicle(exit_pos: Vector3) -> void:
	is_in_vehicle = false
	_current_vehicle = null
	global_position = exit_pos
	rotation = Vector3.ZERO
	_col_shape.disabled = false
	animator.trigger_vehicle_exit()
	if camera_rig and camera_rig.has_method("set_vehicle_mode"):
		camera_rig.set_vehicle_mode(null)
	GameEvents.player_state_changed.emit("Standing")
