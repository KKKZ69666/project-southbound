class_name InspectInteractable
extends Interactable
## Inspectable world landmark, notice board, workbench, or prop displaying contextual lore.

@export_multiline var inspection_text: String = ""

func _ready() -> void:
	interact_type = "inspect"
	action_verb = "Inspect"
	super._ready()

func execute(player: Node3D) -> void:
	if player.has_method("play_action_animation"):
		player.play_action_animation("interact")
	GameEvents.dialogue_requested.emit(display_name, "Inspect", [inspection_text])
