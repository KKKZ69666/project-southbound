class_name CameraTouchPad
extends Control
## Right-side multi-touch camera rotation pad for Android.
## Tracks its own touch index so simultaneous left-joystick + right-camera drag works smoothly.

var _touch_index: int = -1

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS

func _gui_input(event: InputEvent) -> void:
	if PlayerInput.input_locked:
		_touch_index = -1
		return
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		if ev.pressed and _touch_index == -1:
			_touch_index = ev.index
			accept_event()
		elif not ev.pressed and ev.index == _touch_index:
			_touch_index = -1
			accept_event()
	elif event is InputEventScreenDrag:
		var ev := event as InputEventScreenDrag
		if ev.index == _touch_index:
			PlayerInput.add_touch_camera_delta(ev.relative)
			accept_event()
