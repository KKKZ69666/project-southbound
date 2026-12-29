extends Node
## Global event bus for MILESTONE 87 decoupling player, HUD, NPCs, dialogue, and world interactions.

signal interaction_target_changed(target: Node, prompt_text: String, action_verb: String)
signal interaction_executed(target: Node)
signal dialogue_requested(speaker_name: String, speaker_role: String, lines: Array)
signal dialogue_closed()
signal notification_requested(message: String, duration: float)
signal player_stats_changed(health: float, max_health: float, stamina: float, max_stamina: float)
signal player_state_changed(state_label: String)
signal district_changed(district_name: String)
signal pause_toggled(is_paused: bool)
signal item_picked_up(item_id: String, display_name: String)
signal vehicle_entered(vehicle: Node, category: String, display_name: String)
signal vehicle_exited(vehicle: Node)
