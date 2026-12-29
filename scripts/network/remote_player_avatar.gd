class_name RemotePlayerAvatar
extends Node3D
## Visual-only interpolated representation of a remote multiplayer peer in MILESTONE 87.
## Strictly decoupled from local input and server simulation so the same architecture
## runs cleanly on listen-servers, clients, and future headless Linux dedicated servers.

const RYUDX_MODEL_PATH := "res://assets/characters/ryudx/ryudx.glb"

var peer_id: int = -1
var display_name: String = "Player"
var accent_color: Color = Color(0.32, 0.86, 0.96)

var model_pivot: Node3D
var animator: CharacterAnimator
var name_label: Label3D

var _target_pos: Vector3 = Vector3.ZERO
var _target_rot_y: float = PI
var _target_speed: float = 0.0
var _target_vel_y: float = 0.0
var _target_on_floor: bool = true
var _target_crouching: bool = false
var _target_sprinting: bool = false
var _has_snapshot: bool = false

func configure(p_peer_id: int, p_name: String, p_accent: Color, spawn_pos: Vector3) -> void:
	peer_id = p_peer_id
	display_name = p_name
	accent_color = p_accent
	global_position = spawn_pos
	_target_pos = spawn_pos
	name = "RemotePlayer_%d" % peer_id

func _ready() -> void:
	add_to_group("remote_players")
	model_pivot = Node3D.new()
	model_pivot.name = "ModelPivot"
	add_child(model_pivot)

	if ResourceLoader.exists(RYUDX_MODEL_PATH):
		var packed := load(RYUDX_MODEL_PATH) as PackedScene
		if packed:
			var inst := packed.instantiate() as Node3D
			inst.name = "RemoteRyuDXModel"
			model_pivot.add_child(inst)
			animator = CharacterAnimator.new()
			animator.name = "CharacterAnimator"
			add_child(animator)
			animator.bind_model(inst, false)

	name_label = Label3D.new()
	name_label.name = "NameTag"
	name_label.text = display_name
	name_label.position = Vector3(0.0, 2.08, 0.0)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.font_size = 28
	name_label.pixel_size = 0.0045
	name_label.modulate = accent_color
	name_label.outline_modulate = Color(0.04, 0.05, 0.07, 0.95)
	name_label.outline_size = 6
	add_child(name_label)

func apply_network_snapshot(pos: Vector3, rot_y: float, speed: float, vel_y: float,
		on_floor: bool, crouching: bool, sprinting: bool) -> void:
	if not _has_snapshot or global_position.distance_to(pos) > NetworkConfig.REMOTE_SNAP_DISTANCE:
		global_position = pos
		if model_pivot:
			model_pivot.rotation.y = rot_y
		_has_snapshot = true
	_target_pos = pos
	_target_rot_y = rot_y
	_target_speed = speed
	_target_vel_y = vel_y
	_target_on_floor = on_floor
	_target_crouching = crouching
	_target_sprinting = sprinting

func update_display_name(new_name: String) -> void:
	display_name = new_name
	if name_label:
		name_label.text = display_name

func _process(delta: float) -> void:
	if not _has_snapshot:
		return
	var pos_alpha := 1.0 - exp(-NetworkConfig.REMOTE_POS_LERP_SPEED * delta)
	var rot_alpha := 1.0 - exp(-NetworkConfig.REMOTE_ROT_LERP_SPEED * delta)
	global_position = global_position.lerp(_target_pos, pos_alpha)
	if model_pivot:
		model_pivot.rotation.y = lerp_angle(model_pivot.rotation.y, _target_rot_y, rot_alpha)
	if animator:
		animator.update_locomotion(
			_target_speed,
			_target_on_floor,
			_target_vel_y,
			_target_crouching,
			_target_sprinting,
			false,
			delta
		)
