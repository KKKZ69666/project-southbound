class_name ThirdPersonCamera
extends Node3D
## Smooth third-person follow camera with SpringArm3D collision/obstruction avoidance,
## adjustable zoom presets, desktop mouse-look, and Android touch-drag rotation.

@export var target_offset: Vector3 = Vector3(0.0, 1.48, 0.0)
@export var follow_smooth: float = 12.0
@export var distance_presets: Array[float] = [3.4, 4.8, 6.4]
@export var min_pitch_deg: float = -48.0
@export var max_pitch_deg: float = 38.0

var target: Node3D
var _yaw: float = 0.0
var _pitch: float = -0.22
var _dist_index: int = 1
var _current_dist: float = 4.8

var _pitch_pivot: Node3D
var _spring_arm: SpringArm3D
var camera: Camera3D

func _ready() -> void:
	top_level = true

	_pitch_pivot = Node3D.new()
	_pitch_pivot.name = "PitchPivot"
	add_child(_pitch_pivot)

	_spring_arm = SpringArm3D.new()
	_spring_arm.name = "CameraSpringArm"
	_spring_arm.spring_length = distance_presets[_dist_index]
	_spring_arm.margin = 0.25
	_spring_arm.collision_mask = 1 | 32 # layer 1 (world) | layer 6 (camera_blocker)
	var sphere := SphereShape3D.new()
	sphere.radius = 0.22
	_spring_arm.shape = sphere
	_pitch_pivot.add_child(_spring_arm)

	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = 62.0
	camera.near = 0.12
	camera.far = 420.0
	camera.current = true
	_spring_arm.add_child(camera)

func set_target(t: Node3D) -> void:
	target = t
	if target:
		global_position = target.global_position + target_offset

func get_yaw() -> float:
	return _yaw

func cycle_distance() -> void:
	_dist_index = (_dist_index + 1) % distance_presets.size()

func _unhandled_input(event: InputEvent) -> void:
	if PlayerInput.input_locked:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var sens := GameSettings.camera_sensitivity
		var y_sign := -1.0 if GameSettings.invert_y else 1.0
		_yaw -= event.relative.x * sens
		_pitch = clampf(
			_pitch - event.relative.y * sens * y_sign,
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if not OS.has_feature("android"):
			Input.set_mouse_mode(
				Input.MOUSE_MODE_VISIBLE if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
			)

func _physics_process(delta: float) -> void:
	if not target or not is_instance_valid(target):
		return

	if PlayerInput.consume_camera_zoom_pressed():
		cycle_distance()

	# Consume Android touch-drag & gamepad right-stick camera delta
	var look_delta := PlayerInput.consume_camera_delta()
	if look_delta.length_squared() > 0.0001:
		var sens := GameSettings.touch_camera_sensitivity
		var y_sign := -1.0 if GameSettings.invert_y else 1.0
		_yaw -= look_delta.x * sens
		_pitch = clampf(
			_pitch - look_delta.y * sens * y_sign,
			deg_to_rad(min_pitch_deg),
			deg_to_rad(max_pitch_deg)
		)

	# Smoothly follow target
	var desired_pos := target.global_position + target_offset
	global_position = global_position.lerp(desired_pos, clampf(follow_smooth * delta, 0.0, 1.0))

	# Smoothly adjust spring length
	_current_dist = lerpf(_current_dist, distance_presets[_dist_index], clampf(8.0 * delta, 0.0, 1.0))
	_spring_arm.spring_length = _current_dist

	rotation.y = _yaw
	_pitch_pivot.rotation.x = _pitch
