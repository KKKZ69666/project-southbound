class_name VehicleInteractable
extends Interactable
## Stage 1 parked vehicle interactable supporting RyuDX vehicle entry/exit animations
## and seated cabin placement. Full driving physics are scheduled for Stage 2.

var seat_marker: Node3D
var exit_marker: Node3D
var _occupant: Node3D = null

func _ready() -> void:
	interact_type = "vehicle"
	action_verb = "Enter"
	interaction_radius = 3.2
	show_marker = true
	marker_offset = Vector3(0.0, 2.1, 0.0)
	super._ready()

func execute(player: Node3D) -> void:
	if _occupant == null:
		_occupant = player
		action_verb = "Exit"
		set_marker_visible(false)
		if player.has_method("enter_vehicle"):
			player.enter_vehicle(self, seat_marker.global_transform if seat_marker else global_transform)
		GameEvents.notification_requested.emit(
			"Entered %s (Stage 1 seat test — driving physics arrive in Stage 2)" % display_name, 3.0
		)
	elif _occupant == player:
		_occupant = null
		action_verb = "Enter"
		set_marker_visible(true)
		var out_pos := exit_marker.global_position if exit_marker else (global_position + global_transform.basis.x * 2.2)
		if player.has_method("exit_vehicle"):
			player.exit_vehicle(out_pos)
		GameEvents.notification_requested.emit("Exited %s" % display_name, 1.8)
