class_name CharacterAnimator
extends Node
## Reusable humanoid animation controller for RyuDX and all NPCs.
## Connects to the GLB's AnimationPlayer, enforces loop flags, blends smoothly between
## locomotion states, matches playback speed to authored stride velocity (preventing foot slide),
## and supports one-shot action overrides.

const LOOP_CLIPS := {
	"idle": true,
	"idle_alt": true,
	"walk": true,
	"jog": true,
	"sprint": true,
	"crouch_idle": true,
	"crouch_walk": true,
	"fall": true,
	"talk": true,
	"work": true,
	"wait_lean": true,
	"sit_drive": true,
}

const AUTHORED_SPEED := {
	"walk": 1.45,
	"jog": 3.40,
	"sprint": 6.00,
	"crouch_walk": 1.10,
}

var anim_player: AnimationPlayer
var current_clip: String = ""
var _one_shot_active: bool = false
var _one_shot_timer: float = 0.0
var _idle_alt_timer: float = 7.0
var _distance_culled: bool = false

func bind_model(model_root: Node) -> void:
	anim_player = _find_anim_player(model_root)
	if not anim_player:
		push_warning("CharacterAnimator: No AnimationPlayer found under %s" % model_root.name)
		return
	# Configure loop modes cleanly on all imported animations
	for aname in anim_player.get_animation_list():
		var anim := anim_player.get_animation(aname)
		if anim:
			anim.loop_mode = Animation.LOOP_LINEAR if LOOP_CLIPS.get(aname, false) else Animation.LOOP_NONE
	play_clip("idle", 0.0)

func _find_anim_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	for child in root.get_children():
		var found := _find_anim_player(child)
		if found:
			return found
	return null

func set_culled(culled: bool) -> void:
	if _distance_culled == culled:
		return
	_distance_culled = culled
	if anim_player:
		anim_player.active = not culled

func _process(delta: float) -> void:
	if _one_shot_active:
		_one_shot_timer -= delta
		if _one_shot_timer <= 0.0:
			_one_shot_active = false

func is_playing_one_shot() -> bool:
	return _one_shot_active

func play_one_shot(clip_name: String, blend: float = 0.14) -> void:
	if not anim_player or not anim_player.has_animation(clip_name):
		return
	var anim := anim_player.get_animation(clip_name)
	_one_shot_active = true
	_one_shot_timer = maxf(0.15, anim.length - 0.05) if anim else 0.6
	current_clip = clip_name
	anim_player.speed_scale = 1.0
	anim_player.play(clip_name, blend)

func play_clip(clip_name: String, blend: float = 0.18, speed_scale: float = 1.0) -> void:
	if not anim_player or _distance_culled:
		return
	if not anim_player.has_animation(clip_name):
		return
	if current_clip != clip_name or not anim_player.is_playing():
		current_clip = clip_name
		anim_player.play(clip_name, blend)
	anim_player.speed_scale = clampf(speed_scale, 0.45, 1.85)

func update_locomotion(horizontal_speed: float, on_floor: bool, vertical_vel: float,
		is_crouching: bool, is_sprinting: bool, is_seated: bool, delta: float) -> void:
	if not anim_player or _distance_culled:
		return
	if _one_shot_active:
		return
	if is_seated:
		play_clip("sit_drive", 0.2, 1.0)
		return
	if not on_floor:
		if vertical_vel > 1.2 and current_clip != "fall":
			play_clip("jump_start", 0.10, 1.0)
		else:
			play_clip("fall", 0.16, 1.0)
		return

	if is_crouching:
		if horizontal_speed > 0.20:
			var sc := horizontal_speed / float(AUTHORED_SPEED["crouch_walk"])
			play_clip("crouch_walk", 0.16, sc)
		else:
			play_clip("crouch_idle", 0.20, 1.0)
		return

	if horizontal_speed < 0.18:
		_idle_alt_timer -= delta
		if _idle_alt_timer <= 0.0:
			_idle_alt_timer = randf_range(8.0, 14.0)
			if anim_player.has_animation("idle_alt"):
				play_one_shot("idle_alt", 0.3)
				return
		play_clip("idle", 0.22, 1.0)
	elif horizontal_speed < 2.25:
		var sc := horizontal_speed / float(AUTHORED_SPEED["walk"])
		play_clip("walk", 0.18, sc)
	elif is_sprinting or horizontal_speed >= 4.75:
		var sc := horizontal_speed / float(AUTHORED_SPEED["sprint"])
		play_clip("sprint", 0.16, sc)
	else:
		var sc := horizontal_speed / float(AUTHORED_SPEED["jog"])
		play_clip("jog", 0.16, sc)
