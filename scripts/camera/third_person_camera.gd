class_name ThirdPersonCamera
extends Node3D
## Smooth third-person follow camera with SpringArm3D collision/obstruction avoidance,
## safe pitch clamping (prevents unintended extreme low-angle ground views),
## adjustable zoom presets, desktop mouse-look, and Android touch-drag rotation.

@export var target_offset: Vector3 = Vector3(0.0, 1.52, 0.0)
@export var follow_smooth: float = 11.0
@export var distance_presets: Array[float] = [3.2, 4.4, 5.8]
@export var min_pitch_deg: float = -40.0 # Looking down from above
@export var max_pitch_deg: float = 12.0  # Gentle upward tilt only; never dips to pavement

var target: Node3D
var vehicle_target: VehicleBase = null
var _yaw: float = 0.0
var _pitch: float = deg_to_rad(-14.0)
var _dist_index: int = 1
var _current_dist: float = 4.4
var _manual_look_cooldown: float = 0.0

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
	_spring_arm.margin = 0.28
	_spring_arm.collision_mask = 1 | 32 # layer 1 (world) | layer 6 (camera_blocker)
	var sphere := SphereShape3D.new()
	sphere.radius = 0.24
	_spring_arm.shape = sphere
	_pitch_pivot.add_child(_spring_arm)

	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = 60.0
	camera.near = 0.12
	camera.far = 420.0
	camera.current = true
	_spring_arm.add_child(camera)

func set_target(t: Node3D) -> void:
	target = t
	if target:
		global_position = target.global_position + target_offset

func set_vehicle_mode(veh: VehicleBase) -> void:
	vehicle_target = veh
	_manual_look_cooldown = 0.0
	if veh:
		# Snap smoothly behind vehicle heading
		_yaw = veh.rotation.y + PI
		_pitch = deg_to_rad(-15.0)
		_dist_index = 1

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
		_manual_look_cooldown = 2.2
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if not OS.has_feature("android"):
			Input.set_mouse_mode(
				Input.MOUSE_MODE_VISIBLE if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
			)

func _physics_process(delta: float) -> void:
	var active_target: Node3D = vehicle_target if (vehicle_target and is_instance_valid(vehicle_target)) else target
	if not active_target or not is_instance_valid(active_target):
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
		_manual_look_cooldown = 2.2
	elif _manual_look_cooldown > 0.0:
		_manual_look_cooldown = maxf(0.0, _manual_look_cooldown - delta)

	# Vehicle chase camera: auto-align behind driving direction & widen chase distance + speed FOV
	var desired_offset := target_offset
	var desired_dist := distance_presets[_dist_index]
	var desired_fov := 60.0
	if vehicle_target and is_instance_valid(vehicle_target):
		var is_moto := (vehicle_target.category == "motorcycle")
		desired_offset = Vector3(0.0, 1.55 if is_moto else 1.95, 0.0)
		var v_dists: Array = [3.8, 5.0, 6.4] if is_moto else [5.2, 6.8, 8.6]
		desired_dist = float(v_dists[_dist_index % v_dists.size()])
		var spd := absf(vehicle_target.current_speed)
		desired_fov = lerpf(60.0, 69.0, clampf(spd / 28.0, 0.0, 1.0))
		if _manual_look_cooldown <= 0.0 and spd > 1.2:
			var chase_yaw := vehicle_target.rotation.y + (PI if vehicle_target.current_speed >= 0.0 else 0.0)
			_yaw = lerp_angle(_yaw, chase_yaw, 1.0 - exp(-3.6 * delta))

	# Frame-rate independent exponential follow damping
	var follow_alpha := 1.0 - exp(-follow_smooth * delta)
	var desired_pos := active_target.global_position + desired_offset
	global_position = global_position.lerp(desired_pos, follow_alpha)

	# Smoothly adjust spring length & FOV
	var zoom_alpha := 1.0 - exp(-7.5 * delta)
	_current_dist = lerpf(_current_dist, desired_dist, zoom_alpha)
	_spring_arm.spring_length = _current_dist
	camera.fov = lerpf(camera.fov, desired_fov, zoom_alpha)

	rotation.y = _yaw
	_pitch_pivot.rotation.x = _pitch

	# Hard safety floor clamp so camera never dips below ankle/ground height
	var min_cam_y := active_target.global_position.y + 0.65
	if camera.global_position.y < min_cam_y:
		camera.global_position.y = min_cam_y
