extends Node
## Captures live gameplay animation showcase frames & contact-sheet poses directly
## from the running MILESTONE 87 Godot 4.7.2 game.

const OUT_DIR := "res://docs/screenshots"
const ANIM_DIR := "res://docs/screenshots/anim_frames"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ANIM_DIR))
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	add_child(main)
	call_deferred("_capture_sequence", main)

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _save_shot(dir_res: String, filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img:
		var abs_path := ProjectSettings.globalize_path(dir_res.path_join(filename))
		img.save_png(abs_path)
		print("SAVED_SHOT:", abs_path)

func _capture_sequence(main: Node) -> void:
	await _wait_frames(6)
	var player := main.get_node("RyuDX") as PlayerController
	var hud := main.get_node("MobileHUD") as MobileHUD

	if hud and hud._title_panel:
		hud._title_panel.visible = false
		hud._gameplay_root.visible = true
		PlayerInput.input_locked = false

	# 1. Default gameplay view behind RyuDX
	await _wait_frames(6)
	await _save_shot(OUT_DIR, "01_gameplay_ryudx_hud.png")

	# 2. Live animated gameplay sequence (12 frames of RyuDX running + jumping with HUD!)
	PlayerInput.touch_move_vector = Vector2(0.0, -1.0)
	PlayerInput.touch_sprint_held = false
	for f_idx in range(8):
		for _p in range(3):
			await get_tree().physics_frame
		await _save_shot(ANIM_DIR, "live_%02d.png" % f_idx)
	PlayerInput.trigger_touch_jump()
	for f_idx in range(8, 16):
		for _p in range(3):
			await get_tree().physics_frame
		await _save_shot(ANIM_DIR, "live_%02d.png" % f_idx)
	PlayerInput.touch_move_vector = Vector2.ZERO
	await _wait_frames(4)

	# 3. Side/3-4 Action Pose Showcase directly in-engine (Walk, Run, Sprint, Jump, Crouch, Punch, Combat Guard, Sit Drive)
	var shot_cam := Camera3D.new()
	shot_cam.fov = 50.0
	add_child(shot_cam)
	shot_cam.current = true
	if hud:
		hud._gameplay_root.visible = false

	player.global_position = Vector3(2.8, 0.22, 11.0)
	player.model_pivot.rotation = Vector3(0.0, PI, 0.0)
	player.set_physics_process(false)

	var poses := [
		["pose_01_idle.png", "idle", 0.4],
		["pose_02_walk.png", "walk", 0.25],
		["pose_03_run.png", "run", 0.20],
		["pose_04_sprint.png", "sprint", 0.14],
		["pose_05_jump.png", "jump_start", 0.32],
		["pose_06_crouch.png", "crouch_walk", 0.25],
		["pose_07_punch.png", "punch", 0.24],
		["pose_08_guard.png", "combat_guard", 0.30],
	]
	shot_cam.global_position = player.global_position + Vector3(2.2, 1.35, -1.3)
	shot_cam.look_at(player.global_position + Vector3(0.0, 0.96, 0.0), Vector3.UP)

	var ap := player.animator.anim_player
	for item in poses:
		if ap and ap.has_animation(item[1]):
			ap.play(item[1], 0.0)
			ap.seek(float(item[2]), true)
			ap.pause()
		await _wait_frames(3)
		await _save_shot(ANIM_DIR, item[0])

	get_tree().quit(0)
