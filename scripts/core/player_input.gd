extends Node
## Unified input aggregator combining Android multi-touch HUD controls,
## keyboard/mouse, and gamepad into one clean interface for Player & Camera.

var touch_move_vector: Vector2 = Vector2.ZERO
var touch_camera_delta: Vector2 = Vector2.ZERO
var touch_sprint_held: bool = false
var touch_crouch_toggled: bool = false
var touch_gas_held: bool = false
var touch_brake_held: bool = false
var touch_steer_left_held: bool = false
var touch_steer_right_held: bool = false
var _touch_jump_queued: bool = false
var _touch_interact_queued: bool = false
var _touch_attack_queued: bool = false
var _touch_zoom_queued: bool = false
var _touch_horn_queued: bool = false
var _touch_exit_vehicle_queued: bool = false

var input_locked: bool = false

func get_move_vector() -> Vector2:
	if input_locked:
		return Vector2.ZERO
	var kb := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var combined := kb + touch_move_vector
	if combined.length() > 1.0:
		combined = combined.normalized()
	return combined

func get_vehicle_throttle() -> float:
	if input_locked:
		return 0.0
	var t := 0.0
	if touch_gas_held or Input.is_action_pressed("move_forward"):
		t += 1.0
	if touch_brake_held or Input.is_action_pressed("move_backward") or Input.is_action_pressed("jump"):
		t -= 1.0
	return clampf(t, -1.0, 1.0)

func get_vehicle_steer() -> float:
	if input_locked:
		return 0.0
	var s := 0.0
	if touch_steer_left_held or Input.is_action_pressed("move_left"):
		s -= 1.0
	if touch_steer_right_held or Input.is_action_pressed("move_right"):
		s += 1.0
	if absf(s) < 0.01 and absf(touch_move_vector.x) > 0.15:
		s = touch_move_vector.x
	return clampf(s, -1.0, 1.0)

func consume_camera_delta() -> Vector2:
	var d := touch_camera_delta
	touch_camera_delta = Vector2.ZERO
	if input_locked:
		return Vector2.ZERO
	# Right-stick gamepad look support
	var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(rx) > 0.18 or absf(ry) > 0.18:
		d += Vector2(rx, ry) * 18.0
	return d

func add_touch_camera_delta(delta: Vector2) -> void:
	touch_camera_delta += delta

func is_sprint_held() -> bool:
	if input_locked:
		return false
	return touch_sprint_held or Input.is_action_pressed("sprint")

func consume_jump_pressed() -> bool:
	if input_locked:
		_touch_jump_queued = false
		return false
	var pressed := _touch_jump_queued or Input.is_action_just_pressed("jump")
	_touch_jump_queued = false
	return pressed

func consume_crouch_toggled() -> bool:
	if input_locked:
		touch_crouch_toggled = false
		return false
	var pressed := touch_crouch_toggled or Input.is_action_just_pressed("crouch")
	touch_crouch_toggled = false
	return pressed

func consume_interact_pressed() -> bool:
	if input_locked:
		_touch_interact_queued = false
		return false
	var pressed := _touch_interact_queued or Input.is_action_just_pressed("interact")
	_touch_interact_queued = false
	return pressed

func consume_attack_pressed() -> bool:
	if input_locked:
		_touch_attack_queued = false
		return false
	var pressed := _touch_attack_queued or Input.is_action_just_pressed("attack")
	_touch_attack_queued = false
	return pressed

func consume_camera_zoom_pressed() -> bool:
	var pressed := _touch_zoom_queued or Input.is_action_just_pressed("camera_zoom")
	_touch_zoom_queued = false
	return pressed

func consume_horn_pressed() -> bool:
	if input_locked:
		_touch_horn_queued = false
		return false
	var pressed := _touch_horn_queued or Input.is_key_pressed(KEY_H)
	_touch_horn_queued = false
	return pressed

func consume_exit_vehicle_pressed() -> bool:
	if input_locked:
		_touch_exit_vehicle_queued = false
		return false
	var pressed := _touch_exit_vehicle_queued
	_touch_exit_vehicle_queued = false
	return pressed

func trigger_touch_jump() -> void:
	_touch_jump_queued = true

func trigger_touch_crouch() -> void:
	touch_crouch_toggled = true

func trigger_touch_interact() -> void:
	_touch_interact_queued = true

func trigger_touch_attack() -> void:
	_touch_attack_queued = true

func trigger_touch_zoom() -> void:
	_touch_zoom_queued = true

func trigger_touch_horn() -> void:
	_touch_horn_queued = true

func trigger_touch_exit_vehicle() -> void:
	_touch_exit_vehicle_queued = true
