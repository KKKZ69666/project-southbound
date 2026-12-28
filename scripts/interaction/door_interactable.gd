class_name DoorInteractable
extends Interactable
## Openable & closeable hinged 3D door with solid collision and smooth swing animation.

@export var open_angle_deg: float = 95.0
@export var swing_duration: float = 0.45

var is_open: bool = false
var _hinge: Node3D
var _tween: Tween

func setup_door(hinge_node: Node3D, label: String = "Door") -> void:
	_hinge = hinge_node
	display_name = label
	interact_type = "door"
	interaction_radius = 2.4
	_refresh_verb()

func _refresh_verb() -> void:
	action_verb = "Close" if is_open else "Open"

func execute(player: Node3D) -> void:
	if not _hinge:
		return
	is_open = not is_open
	_refresh_verb()
	if player.has_method("play_action_animation"):
		player.play_action_animation("door_open" if is_open else "door_close")
	if _tween and _tween.is_running():
		_tween.kill()
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var target_y := deg_to_rad(open_angle_deg) if is_open else 0.0
	_tween.tween_property(_hinge, "rotation:y", target_y, swing_duration)
	GameEvents.notification_requested.emit(
		"%s %s." % ["Opened" if is_open else "Closed", display_name], 1.6
	)
