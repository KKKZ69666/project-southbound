class_name CharacterAnimator
extends Node
## Deterministic 14-state humanoid Animation State Machine for RyuDX and all NPCs.
## Features:
## - Explicit AnimState enum (Idle, Walk, Run, Sprint, Jump, Fall, Land, Crouch,
##   CrouchWalk, Interaction, VehicleEnter, VehicleIdle, VehicleExit, Combat)
## - Hysteresis thresholds to eliminate locomotion state flickering
## - Stride-matched playback speed (prevents foot sliding)
## - Interruptible action recovery windows (responsive movement feel)
## - 3-tier Android Animation LOD (Full / 15Hz Throttled / Culled)
## - Desynchronized phase & speed variation for NPCs

enum AnimState {
	IDLE,
	WALK,
	RUN,
	SPRINT,
	JUMP,
	FALL,
	LAND,
	CROUCH,
	CROUCH_WALK,
	INTERACTION,
	VEHICLE_ENTER,
	VEHICLE_IDLE,
	VEHICLE_EXIT,
	COMBAT,
}

const LOOP_CLIPS := {
	"idle": true,
	"idle_alt": true,
	"walk": true,
	"jog": true,
	"run": true,
	"sprint": true,
	"crouch_idle": true,
	"crouch_walk": true,
	"fall": true,
	"talk": true,
	"work": true,
	"wait_lean": true,
	"sit_drive": true,
	"steer_left": true,
	"steer_right": true,
	"sit_bench": true,
	"combat_guard": true,
}

const AUTHORED_SPEED := {
	"walk": 1.45,
	"jog": 3.45,
	"run": 3.45,
	"sprint": 6.10,
	"crouch_walk": 1.15,
}

var anim_player: AnimationPlayer
var state: AnimState = AnimState.IDLE
var current_clip: String = ""

var _action_timer: float = 0.0
var _action_interrupt_at: float = 0.0
var _combat_guard_timer: float = 0.0
var _idle_alt_timer: float = 7.5
var _speed_jitter: float = 1.0

# 3-tier Android LOD: 0 = full 60Hz, 1 = 15Hz throttled, 2 = culled
var lod_tier: int = 0
var _lod_accum: float = 0.0

func bind_model(model_root: Node, randomize_phase: bool = false) -> void:
	anim_player = _find_anim_player(model_root)
	if not anim_player:
		push_warning("CharacterAnimator: No AnimationPlayer found under %s" % model_root.name)
		return
	for aname in anim_player.get_animation_list():
		var anim := anim_player.get_animation(aname)
		if anim:
			anim.loop_mode = Animation.LOOP_LINEAR if LOOP_CLIPS.get(aname, false) else Animation.LOOP_NONE
	if randomize_phase:
		_speed_jitter = randf_range(0.93, 1.07)
		_idle_alt_timer = randf_range(5.0, 14.0)
	play_clip("idle", 0.0, 1.0)
	if randomize_phase and anim_player.has_animation("idle"):
		var l := anim_player.get_animation("idle").length
		anim_player.seek(randf() * l, true)

func _find_anim_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	for child in root.get_children():
		var found := _find_anim_player(child)
		if found:
			return found
	return null

func set_lod_tier(tier: int) -> void:
	if lod_tier == tier:
		return
	lod_tier = tier
	if not anim_player:
		return
	if tier >= 2:
		anim_player.active = false
	elif tier == 1:
		anim_player.active = true
		anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	else:
		anim_player.active = true
		anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE

func set_culled(culled: bool) -> void:
	set_lod_tier(2 if culled else 0)

func _process(delta: float) -> void:
	if lod_tier == 1 and anim_player and anim_player.active:
		_lod_accum += delta
		if _lod_accum >= 0.066: # ~15 Hz mid-distance LOD update
			anim_player.advance(_lod_accum)
			_lod_accum = 0.0

	if _action_timer > 0.0:
		_action_timer -= delta
		if _action_timer <= 0.0:
			_on_action_finished()
	if _combat_guard_timer > 0.0:
		_combat_guard_timer -= delta
		if _combat_guard_timer <= 0.0 and state == AnimState.COMBAT and _action_timer <= 0.0:
			state = AnimState.IDLE

func _on_action_finished() -> void:
	match state:
		AnimState.VEHICLE_ENTER:
			state = AnimState.VEHICLE_IDLE
			play_clip("sit_drive", 0.16, 1.0)
		AnimState.VEHICLE_EXIT:
			state = AnimState.IDLE
			play_clip("idle", 0.18, 1.0)
		AnimState.COMBAT:
			if _combat_guard_timer > 0.0:
				play_clip("combat_guard", 0.14, 1.0)
			else:
				state = AnimState.IDLE
		AnimState.LAND, AnimState.INTERACTION, AnimState.JUMP:
			state = AnimState.IDLE

func is_in_locked_action() -> bool:
	return _action_timer > _action_interrupt_at

func play_one_shot(clip_name: String, blend: float = 0.12, target_state: AnimState = AnimState.INTERACTION,
		interruptible_ratio: float = 0.65) -> void:
	if not anim_player or not anim_player.has_animation(clip_name):
		return
	var anim := anim_player.get_animation(clip_name)
	var dur := maxf(0.16, anim.length - 0.04) if anim else 0.55
	state = target_state
	_action_timer = dur
	_action_interrupt_at = dur * (1.0 - clampf(interruptible_ratio, 0.0, 1.0))
	current_clip = clip_name
	anim_player.speed_scale = _speed_jitter
	anim_player.play(clip_name, blend)

func trigger_combat(clip_name: String = "punch", keep_guard_sec: float = 2.2) -> void:
	_combat_guard_timer = keep_guard_sec
	play_one_shot(clip_name, 0.09, AnimState.COMBAT, 0.58)

func trigger_vehicle_enter() -> void:
	play_one_shot("car_enter", 0.12, AnimState.VEHICLE_ENTER, 1.0)

func trigger_vehicle_exit() -> void:
	play_one_shot("car_exit", 0.12, AnimState.VEHICLE_EXIT, 0.85)

func play_clip(clip_name: String, blend: float = 0.18, speed_scale: float = 1.0) -> void:
	if not anim_player or lod_tier >= 2:
		return
	var resolved := clip_name
	if not anim_player.has_animation(resolved):
		if resolved == "run" and anim_player.has_animation("jog"):
			resolved = "jog"
		else:
			return
	if current_clip != resolved or not anim_player.is_playing():
		current_clip = resolved
		anim_player.play(resolved, blend)
	anim_player.speed_scale = clampf(speed_scale * _speed_jitter, 0.45, 1.90)

func update_locomotion(horizontal_speed: float, on_floor: bool, vertical_vel: float,
		is_crouching: bool, is_sprinting: bool, is_seated: bool, delta: float,
		steer_input: float = 0.0) -> void:
	if not anim_player or lod_tier >= 2:
		return

	# Vehicle states take highest priority
	if is_seated:
		if state == AnimState.VEHICLE_ENTER and _action_timer > 0.0:
			return
		state = AnimState.VEHICLE_IDLE
		if steer_input < -0.25 and anim_player.has_animation("steer_left"):
			play_clip("steer_left", 0.18, 1.0)
		elif steer_input > 0.25 and anim_player.has_animation("steer_right"):
			play_clip("steer_right", 0.18, 1.0)
		else:
			play_clip("sit_drive", 0.20, 1.0)
		return

	# Allow movement input to cleanly interrupt recovery tails of LAND / INTERACTION / COMBAT
	if _action_timer > 0.0:
		if is_in_locked_action():
			return
		if horizontal_speed > 0.45:
			_action_timer = 0.0
			_combat_guard_timer = 0.0
		else:
			return

	# Airborne states
	if not on_floor:
		if vertical_vel > 1.4 and state != AnimState.FALL:
			state = AnimState.JUMP
			play_clip("jump_start", 0.08, 1.0)
		else:
			state = AnimState.FALL
			play_clip("fall", 0.16, 1.0)
		return

	# Crouch states (with hysteresis)
	if is_crouching:
		if horizontal_speed > (0.14 if state == AnimState.CROUCH_WALK else 0.24):
			state = AnimState.CROUCH_WALK
			play_clip("crouch_walk", 0.16, horizontal_speed / float(AUTHORED_SPEED["crouch_walk"]))
		else:
			state = AnimState.CROUCH
			play_clip("crouch_idle", 0.20, 1.0)
		return

	# Combat guard stance while standing still right after a jab
	if state == AnimState.COMBAT and _combat_guard_timer > 0.0 and horizontal_speed < 0.28:
		play_clip("combat_guard", 0.16, 1.0)
		return
	elif horizontal_speed >= 0.35:
		_combat_guard_timer = 0.0

	# Standing Locomotion with Hysteresis (prevents Walk <-> Run <-> Sprint flicker!)
	var walk_enter := 0.22
	var walk_exit := 0.12
	var run_enter := 2.35
	var run_exit := 2.00
	var sprint_enter := 4.85
	var sprint_exit := 4.35

	var next_state := state
	if horizontal_speed < walk_exit or (state == AnimState.IDLE and horizontal_speed < walk_enter):
		next_state = AnimState.IDLE
	elif (is_sprinting and horizontal_speed > 3.6) or horizontal_speed >= sprint_enter or (state == AnimState.SPRINT and horizontal_speed >= sprint_exit):
		next_state = AnimState.SPRINT
	elif horizontal_speed >= run_enter or (state == AnimState.RUN and horizontal_speed >= run_exit):
		next_state = AnimState.RUN
	else:
		next_state = AnimState.WALK

	state = next_state
	match state:
		AnimState.IDLE:
			_idle_alt_timer -= delta
			if _idle_alt_timer <= 0.0:
				_idle_alt_timer = randf_range(8.0, 15.0)
				var alt_clip := "idle_look_watch" if (randf() < 0.35 and anim_player.has_animation("idle_look_watch")) else "idle_alt"
				if anim_player.has_animation(alt_clip):
					play_one_shot(alt_clip, 0.28, AnimState.INTERACTION, 0.15)
					return
			play_clip("idle", 0.22, 1.0)
		AnimState.WALK:
			play_clip("walk", 0.18, horizontal_speed / float(AUTHORED_SPEED["walk"]))
		AnimState.RUN:
			play_clip("run", 0.16, horizontal_speed / float(AUTHORED_SPEED["run"]))
		AnimState.SPRINT:
			play_clip("sprint", 0.15, horizontal_speed / float(AUTHORED_SPEED["sprint"]))
