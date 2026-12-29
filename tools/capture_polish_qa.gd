extends Node
## Captures 3 focused 1280x720 screenshots verifying upgraded tree trunks/branches/foliage,
## 195-blade 14-card volumetric grass clumps, and redesigned tactile HUD buttons + joystick.

const OUT_DIR := "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/4dc65ab3-6cc8-46ac-875f-f6b03bd2619b"

func _ready() -> void:
	var packed := load("res://scenes/main/main.tscn") as PackedScene
	var main := packed.instantiate()
	add_child(main)
	call_deferred("_capture_all", main)

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _snap(filename: String) -> void:
	await _wait_frames(6)
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s" % [OUT_DIR, filename]
	img.save_png(path)
	print("Saved screenshot: " + path)

func _capture_all(main: Node) -> void:
	await _wait_frames(8)
	var world := main.get_node("Simpang87World") as WorldBuilder
	var player := main.get_node("RyuDX") as PlayerController
	var hud := main.get_node("MobileHUD") as MobileHUD
	var sw := world.sky_weather
	var tm := sw.time_manager
	var wm := sw.weather_manager
	var streamer := world.world_streamer
	sw.cycle_enabled = false
	wm.auto_weather_enabled = false
	if hud._title_panel:
		hud._title_panel.visible = false
	if hud._gameplay_root:
		hud._gameplay_root.visible = true
	PlayerInput.input_locked = false

	GameSettings.apply_graphics_preset("high")
	tm.set_time(16.85, 0.0, 1)
	wm.set_weather_instant("PARTLY_CLOUDY")
	sw._update_lighting()

	# 1. Live gameplay HUD showing redesigned tactile action buttons, joystick & upgraded trees
	player.global_position = Vector3(-4.0, 0.25, 22.0)
	player.model_pivot.rotation.y = PI
	streamer.force_update_for_position(player.global_position)
	await _snap("polish_01_hud_buttons_trees.png")

	# Free camera for close-up tree trunk/branch/canopy & grass meadow inspection
	var cam := Camera3D.new()
	cam.fov = 58.0
	cam.far = 1400.0
	add_child(cam)
	cam.current = true
	hud._gameplay_root.visible = false

	# 2. Countryside close-up: UV-mapped bark trunks with flared roots & forked branches + lush grass
	tm.set_time(15.2, 0.0, 1)
	sw._update_lighting()
	var p2 := Vector3(355.0, TerrainSampler.get_height(355.0, -210.0), -210.0)
	player.global_position = p2 + Vector3(0.0, 0.3, 0.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = p2 + Vector3(0.0, 2.2, 0.0)
	var t2 := Vector3(395.0, TerrainSampler.get_height(395.0, -245.0) + 2.8, -245.0)
	cam.look_at(t2, Vector3.UP)
	await _snap("polish_02_countryside_trees_grass.png")

	# 3. Pine forest close-up: UV-mapped bark pine trunks, flared roots, dense 76-bough canopies & grass
	var p3 := Vector3(-285.0, TerrainSampler.get_height(-285.0, -230.0), -230.0)
	player.global_position = p3 + Vector3(0.0, 0.3, 0.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = p3 + Vector3(0.0, 2.4, 0.0)
	var t3 := Vector3(-340.0, TerrainSampler.get_height(-340.0, -275.0) + 4.5, -275.0)
	cam.look_at(t3, Vector3.UP)
	await _snap("polish_03_forest_pines_trunks_grass.png")

	print("All 3 Tree/Grass/HUD polish QA screenshots captured successfully.")
	get_tree().quit(0)
