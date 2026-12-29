class_name VehicleInteractable
extends Interactable
## Drivable vehicle interactable supporting both Cars and Motorcycles in MILESTONE 87 (Stage 3.1 Extended).
## Prevents entering vehicles occupied by an NPC driver, attaches RyuDX to the seat, switches
## control & camera to the VehicleBase, and handles safe obstacle-checked exit.

var seat_marker: Node3D
var exit_marker: Node3D
var vehicle_body: VehicleBase = null
var _occupant: Node3D = null

func _ready() -> void:
	interact_type = "vehicle"
	if action_verb == "" or action_verb == "Interact":
		action_verb = "Drive"
	interaction_radius = 3.2
	show_marker = true
	if marker_offset == Vector3.ZERO:
		marker_offset = Vector3(0.0, 2.0, 0.0)
	super._ready()

func execute(player: Node3D) -> void:
	if vehicle_body and vehicle_body.has_npc_driver:
		GameEvents.notification_requested.emit("%s is currently occupied by another driver." % display_name, 2.2)
		return

	if _occupant == null:
		_occupant = player
		action_verb = "Exit"
		set_marker_visible(false)
		if vehicle_body:
			vehicle_body.start_player_drive(player)
		if player.has_method("enter_vehicle"):
			var target_veh: Node3D = vehicle_body if vehicle_body else self
			player.enter_vehicle(target_veh, seat_marker.global_transform if seat_marker else global_transform)
		var cat_verb := "Riding" if (vehicle_body and vehicle_body.category == "motorcycle") else "Driving"
		GameEvents.notification_requested.emit("%s %s — Use Gas / Brake / Steer to drive" % [cat_verb, display_name], 2.6)
	elif _occupant == player:
		_occupant = null
		var out_pos := exit_marker.global_position if exit_marker else (global_position + global_transform.basis.x * 2.0)
		if vehicle_body:
			out_pos = vehicle_body.stop_player_drive()
			action_verb = "Ride" if vehicle_body.category == "motorcycle" else "Drive"
		else:
			action_verb = "Enter"
		set_marker_visible(true)
		if player.has_method("exit_vehicle"):
			player.exit_vehicle(out_pos)
		GameEvents.notification_requested.emit("Exited %s" % display_name, 1.8)
