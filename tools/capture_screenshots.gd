extends Node
## Captures real screenshots from the running MILESTONE 87 game for visual QA.
## Run via: xvfb-run -s "-screen 0 1280x720x24" ~/tools/godot --rendering-driver opengl3 --path . res://tools/capture_screenshots.tscn

const OUT_DIR := "res://docs/screenshots"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	add_child(main)
	call_deferred("_capture_sequence", main)

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _save_shot(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img:
		var abs_path := ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
		img.save_png(abs_path)
		print("SAVED_SHOT:", abs_path)

func _capture_sequence(main: Node) -> void:
	await _wait_frames(6)
	var player := main.get_node("RyuDX") as PlayerController
	var cam_rig := main.get_node("ThirdPersonCamera") as ThirdPersonCamera
	var hud := main.get_node("MobileHUD") as MobileHUD

	# Dismiss title overlay so gameplay HUD is live
	if hud and hud._title_panel:
		hud._title_panel.visible = false
		hud._gameplay_root.visible = true
		PlayerInput.input_locked = false

	# Shot 1: Default Third-Person Gameplay View behind RyuDX (with MobileHUD)
	await _wait_frames(8)
	await _save_shot("01_gameplay_ryudx_hud.png")

	# Shot 2: Front 3/4 closeup of RyuDX (temporary inspection camera)
	var shot_cam := Camera3D.new()
	shot_cam.fov = 52.0
	add_child(shot_cam)
	if hud:
		hud._gameplay_root.visible = false

	shot_cam.global_position = player.global_position + Vector3(1.1, 1.35, -2.3)
	shot_cam.look_at(player.global_position + Vector3(0.0, 0.98, 0.0), Vector3.UP)
	shot_cam.current = true
	await _wait_frames(5)
	await _save_shot("02_ryudx_closeup.png")

	# Shot 3: Pasar & Ruko Selatan street + sculpted palm trees + sidewalks/curbs
	shot_cam.global_position = Vector3(-10.0, 4.5, 4.0)
	shot_cam.look_at(Vector3(-26.0, 3.2, 22.0), Vector3.UP)
	await _wait_frames(5)
	await _save_shot("03_ruko_palms_street.png")

	# Shot 4: Bengkel Motor Jaya + Surya 87 Sedan + RyuDX seated inside
	var sedan := main.find_child("Surya87Sedan", true, false) as VehicleInteractable
	if sedan:
		sedan.execute(player)
		if player.animator and player.animator.anim_player:
			player.animator._one_shot_active = false
			player.animator.play_clip("sit_drive", 0.0, 1.0)
	shot_cam.global_position = Vector3(13.5, 2.4, 12.2)
	shot_cam.look_at(Vector3(18.5, 1.2, 18.2), Vector3.UP)
	await _wait_frames(6)
	await _save_shot("04_bengkel_sedan_ryudx.png")

	get_tree().quit(0)
