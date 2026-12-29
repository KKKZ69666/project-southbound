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
	var base_alpha := 0.52 if _is_pressed else 0.38
	# Soft drop shadow + dark obsidian-glass pad
	draw_circle(center + Vector2(0.0, 3.0), max_radius + 3.0, Color(0.0, 0.0, 0.0, 0.36))
	draw_circle(center, max_radius, Color(0.06, 0.08, 0.11, base_alpha))
	# Inner guide ring
	draw_arc(center, max_radius * 0.56, 0.0, TAU, 36, Color(1.0, 1.0, 1.0, 0.12), 1.4, true)
	# Outer dark casing + brass-gold bezel
	draw_arc(center, max_radius + 1.0, 0.0, TAU, 48, Color(0.03, 0.04, 0.06, 0.86), 3.6, true)
	draw_arc(center, max_radius - 0.5, 0.0, TAU, 48, Color(0.96, 0.78, 0.32, 0.88 if _is_pressed else 0.56), 2.2, true)
	# Sleek directional chevron arrows (N/S/E/W)
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var tip: Vector2 = center + dir * (max_radius - 7.0)
		var perp := Vector2(-dir.y, dir.x)
		var a: Vector2 = tip - dir * 5.5 - perp * 5.0
		var b: Vector2 = tip - dir * 5.5 + perp * 5.0
		var c_col := Color(1.0, 0.86, 0.44, 0.62 if _is_pressed else 0.38)
		draw_line(a, tip, c_col, 2.0, true)
		draw_line(tip, b, c_col, 2.0, true)
	# Tactile beveled thumbstick knob with drop shadow & specular highlight
	var knob_pos := center + _knob_offset
	draw_circle(knob_pos + Vector2(0.0, 3.0), 27.5, Color(0.0, 0.0, 0.0, 0.45))
	draw_circle(knob_pos, 26.5, Color(0.05, 0.06, 0.08, 0.94))
	var knob_col := Color(0.98, 0.78, 0.28, 0.94) if _is_pressed else Color(0.18, 0.21, 0.27, 0.88)
	draw_circle(knob_pos, 24.0, knob_col)
	draw_circle(knob_pos, 15.0, knob_col.lightened(0.14))
	draw_arc(knob_pos + Vector2(0.0, -1.0), 21.0, PI * 1.15, PI * 1.85, 20, Color(1.0, 1.0, 1.0, 0.36), 2.0, true)
	draw_arc(knob_pos, 24.5, 0.0, TAU, 32, Color(1.0, 0.84, 0.38, 0.95 if _is_pressed else 0.72), 2.2, true)
