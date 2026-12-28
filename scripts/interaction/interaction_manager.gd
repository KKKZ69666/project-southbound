class_name InteractionManager
extends Node
## Detects the nearest valid Interactable around the player, emits HUD prompt updates,
## executes interactions with anti-duplicate cooldown, and supports cancellation.

@export var scan_interval: float = 0.08
@export var trigger_cooldown: float = 0.45

var player: Node3D
var current_target: Interactable = null
var _scan_timer: float = 0.0
var _cooldown_timer: float = 0.0

func _ready() -> void:
	player = get_parent() as Node3D

func _process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer -= delta
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = scan_interval
		_update_best_target()

	if current_target and _cooldown_timer <= 0.0:
		if PlayerInput.consume_interact_pressed():
			_execute_current()
	else:
		# Clear stale queued touch press when no target exists
		if PlayerInput.consume_interact_pressed():
			pass

func _update_best_target() -> void:
	if not player or not is_instance_valid(player):
		return
	var best: Interactable = null
	var best_score: float = INF
	var p_pos := player.global_position
	var p_fwd := -player.global_transform.basis.z
	p_fwd.y = 0.0
	if p_fwd.length_squared() > 0.001:
		p_fwd = p_fwd.normalized()

	for node in get_tree().get_nodes_in_group("interactables"):
		var inter := node as Interactable
		if not inter or not inter.can_interact(player):
			continue
		var to_t := inter.get_interaction_point() - p_pos
		var dist := to_t.length()
		var flat := Vector3(to_t.x, 0.0, to_t.z)
		var facing_bonus := 0.0
		if flat.length_squared() > 0.01:
			var dot := p_fwd.dot(flat.normalized())
			facing_bonus = (1.0 - clampf(dot, -1.0, 1.0)) * 0.65
		var score := dist + facing_bonus
		if score < best_score:
			best_score = score
			best = inter

	if best != current_target:
		current_target = best
		if current_target:
			GameEvents.interaction_target_changed.emit(
				current_target, current_target.get_prompt_text(), current_target.action_verb
			)
		else:
			GameEvents.interaction_target_changed.emit(null, "", "")
	elif current_target:
		# Keep dynamic verbs (e.g. Open Door -> Close Door) synced
		GameEvents.interaction_target_changed.emit(
			current_target, current_target.get_prompt_text(), current_target.action_verb
		)

func _execute_current() -> void:
	if not current_target or not current_target.can_interact(player):
		return
	_cooldown_timer = trigger_cooldown
	current_target.execute(player)
	GameEvents.interaction_executed.emit(current_target)

func cancel_interaction() -> void:
	_cooldown_timer = 0.2
	GameEvents.dialogue_closed.emit()
