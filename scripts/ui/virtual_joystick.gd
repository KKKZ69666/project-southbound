class_name TouchVirtualJoystick
extends Control
## Multi-touch virtual movement joystick for Android.
## Tracks its own finger index independently of right-side camera drag and action buttons.

@export var max_radius: float = 68.0

var _touch_index: int = -1
var _knob_offset: Vector2 = Vector2.ZERO
var _is_pressed: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(180, 180)

func _input(event: InputEvent) -> void:
	if not visible or PlayerInput.input_locked:
		if _is_pressed:
			_release()
		return

	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if ev.pressed:
			if _touch_index == -1 and get_global_rect().has_point(ev.position):
				_touch_index = ev.index
				_is_pressed = true
				_update_from_global_pos(ev.position)
				get_viewport().set_input_as_handled()
		elif ev.index == _touch_index:
			_release()
			get_viewport().set_input_as_handled()

	elif event is InputEventScreenDrag:
		var ev := event as InputEventScreenDrag
		if ev.index == _touch_index:
			_update_from_global_pos(ev.position)
			get_viewport().set_input_as_handled()

func _update_from_global_pos(gpos: Vector2) -> void:
	var center := get_global_rect().get_center()
	var delta := gpos - center
	if delta.length() > max_radius:
		delta = delta.normalized() * max_radius
	_knob_offset = delta

	var norm := delta / max_radius
	var deadzone := GameSettings.joystick_deadzone
	var mag := norm.length()
	if mag < deadzone:
		PlayerInput.touch_move_vector = Vector2.ZERO
	else:
		var rescaled := clampf((mag - deadzone) / (1.0 - deadzone) * GameSettings.joystick_sensitivity, 0.0, 1.0)
		PlayerInput.touch_move_vector = norm.normalized() * rescaled
	queue_redraw()

func _release() -> void:
	_touch_index = -1
	_is_pressed = false
	_knob_offset = Vector2.ZERO
	PlayerInput.touch_move_vector = Vector2.ZERO
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var base_alpha := 0.34 if _is_pressed else 0.20
	draw_circle(center, max_radius, Color(0.08, 0.10, 0.14, base_alpha))
	draw_arc(center, max_radius, 0.0, TAU, 36, Color(0.96, 0.80, 0.42, 0.65 if _is_pressed else 0.40), 2.5, true)
	# Subtle cardinal ticks
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(center + dir * (max_radius - 10.0), center + dir * (max_radius - 3.0), Color(1, 1, 1, 0.3), 2.0)
	# Inner thumb knob
	var knob_pos := center + _knob_offset
	var knob_col := Color(1.0, 0.80, 0.36, 0.88) if _is_pressed else Color(0.92, 0.92, 0.90, 0.55)
	draw_circle(knob_pos, 28.0, knob_col)
	draw_arc(knob_pos, 28.0, 0.0, TAU, 24, Color(0.15, 0.12, 0.08, 0.6), 2.0, true)
