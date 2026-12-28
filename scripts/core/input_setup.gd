extends Node
## Ensures all keyboard & gamepad InputMap actions are registered at startup
## so MILESTONE 87 works seamlessly on desktop and Android controllers alike.

func _ready() -> void:
	_bind_key("move_forward", KEY_W, KEY_UP)
	_bind_key("move_backward", KEY_S, KEY_DOWN)
	_bind_key("move_left", KEY_A, KEY_LEFT)
	_bind_key("move_right", KEY_D, KEY_RIGHT)
	_bind_key("jump", KEY_SPACE)
	_bind_key("sprint", KEY_SHIFT)
	_bind_key("crouch", KEY_C, KEY_CTRL)
	_bind_key("interact", KEY_E, KEY_F)
	_bind_key("attack", KEY_J)
	_bind_key("pause", KEY_ESCAPE, KEY_P)
	_bind_key("camera_zoom", KEY_V)

	_bind_joy_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_bind_joy_axis("move_backward", JOY_AXIS_LEFT_Y, 1.0)
	_bind_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_bind_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_bind_joy_button("jump", JOY_BUTTON_A)
	_bind_joy_button("interact", JOY_BUTTON_X)
	_bind_joy_button("crouch", JOY_BUTTON_B)
	_bind_joy_button("sprint", JOY_BUTTON_LEFT_STICK)
	_bind_joy_button("pause", JOY_BUTTON_START)

func _ensure_action(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)

func _bind_key(action: String, key1: Key, key2: Key = KEY_NONE) -> void:
	_ensure_action(action)
	for k in [key1, key2]:
		if k == KEY_NONE:
			continue
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		if not InputMap.action_has_event(action, ev):
			InputMap.action_add_event(action, ev)

func _bind_joy_axis(action: String, axis: JoyAxis, axis_val: float) -> void:
	_ensure_action(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = axis_val
	if not InputMap.action_has_event(action, ev):
		InputMap.action_add_event(action, ev)

func _bind_joy_button(action: String, btn: JoyButton) -> void:
	_ensure_action(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = btn
	if not InputMap.action_has_event(action, ev):
		InputMap.action_add_event(action, ev)
