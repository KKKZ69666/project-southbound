extends Node
## Captures side-profile (Walk/Run/Sprint) AND rear/front clearance shots in Godot 4
## to verify hands never touch the body and locomotion has zero sideways sway.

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
		hud._gameplay_root.visible = false
		PlayerInput.input_locked = false

	var shot_cam := Camera3D.new()
	shot_cam.fov = 42.0
	add_child(shot_cam)
	shot_cam.current = true

	player.global_position = Vector3(2.8, 0.22, 11.0)
	player.set_physics_process(false)
	var ap := player.animator.anim_player

	# Row 1 & 2: Side profile (running left-to-right)
	player.model_pivot.rotation = Vector3(0.0, PI * 0.5, 0.0)
	shot_cam.global_position = player.global_position + Vector3(0.0, 1.02, 3.15)
	shot_cam.look_at(player.global_position + Vector3(0.0, 0.90, 0.0), Vector3.UP)
	for clip_info in [["walk", 1.00], ["run", 0.70]]:
		var cname: String = clip_info[0]
		var dur: float = float(clip_info[1])
		for idx in range(5):
			var t := float(idx) * 0.25 * dur
			if idx == 4:
				t = 0.0
			if ap and ap.has_animation(cname):
				ap.play(cname, 0.0)
				ap.seek(t, true)
				ap.pause()
			await _wait_frames(3)
			await _save_shot(ANIM_DIR, "side_%s_%02d.png" % [cname, idx])

	# Row 3: Rear/Back view (verify arm gap & zero sideways sway in idle, walk, run, sprint!)
	player.model_pivot.rotation = Vector3(0.0, PI, 0.0)
	shot_cam.global_position = player.global_position + Vector3(0.0, 1.15, 2.85)
	shot_cam.look_at(player.global_position + Vector3(0.0, 0.92, 0.0), Vector3.UP)
	var back_samples := [
		["idle", 0.0],
		["walk", 0.0],
		["walk", 0.25],
		["run", 0.0],
		["sprint", 0.0],
	]
	for i in range(back_samples.size()):
		var cname: String = back_samples[i][0]
		var t: float = float(back_samples[i][1])
		if ap and ap.has_animation(cname):
			ap.play(cname, 0.0)
			ap.seek(t, true)
			ap.pause()
		await _wait_frames(3)
		await _save_shot(ANIM_DIR, "back_%02d.png" % i)

	get_tree().quit(0)
