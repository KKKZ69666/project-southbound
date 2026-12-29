extends Node
## Captures live rendered 1280x720 screenshots of all Stage 2 MILESTONE 87 regions,
## lighting modes (Day / Sunset / Night), and ocean/terrain/vegetation for visual QA.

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
	await _wait_frames(4)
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
	var streamer := world.world_streamer
	sw.cycle_enabled = false

	# Dismiss title screen overlay cleanly
	if hud._title_panel:
		hud._title_panel.visible = false
	PlayerInput.input_locked = false

	# Ensure Ultra view distance for scenic shots
	GameSettings.apply_graphics_preset("high")

	# Create a dedicated inspection camera for panoramic district vistas
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 900.0
	add_child(cam)
	cam.current = true

	# 1. Downtown Central City Skyline + Gas Station + Avenue (Daytime)
	sw.set_time_preset("day")
	sw.set_weather("clear")
	player.global_position = Vector3(2.8, 0.25, -76.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-14.0, 14.0, -56.0)
	cam.look_at(Vector3(6.0, 12.0, -145.0), Vector3.UP)
	await _snap("s2_01_downtown_skyline.png")

	# 2. Coastal Region — Pantai Selatan Beach, Palms, Coastal Warung, Pier & Ocean
	player.global_position = Vector3(4.0, TerrainSampler.get_height(4.0, 158.0) + 0.3, 158.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(38.0, 14.0, 142.0)
	cam.look_at(Vector3(-12.0, 0.0, 210.0), Vector3.UP)
	await _snap("s2_02_coastal_ocean_pier.png")

	# 3. Residential District — Bukit Permai Houses, Driveways, Fences & Hills
	player.global_position = Vector3(-122.0, TerrainSampler.get_height(-122.0, -10.0) + 0.3, -10.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-128.0, 12.0, 36.0)
	cam.look_at(Vector3(-108.0, 4.0, -45.0), Vector3.UP)
	await _snap("s2_03_residential_bukit_permai.png")

	# 4. Industrial District — Warehouses, Sawtooth Factories, Smokestacks & Containers
	player.global_position = Vector3(128.0, TerrainSampler.get_height(128.0, 10.0) + 0.3, 10.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(132.0, 15.0, 74.0)
	cam.look_at(Vector3(122.0, 6.0, -12.0), Vector3.UP)
	await _snap("s2_04_industrial_district.png")

	# 5. Forest & Hills + Countryside Rolling 3D Terrain & Pine/Broadleaf Trees
	player.global_position = Vector3(-185.0, TerrainSampler.get_height(-185.0, -120.0) + 0.3, -120.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-152.0, 22.0, -78.0)
	cam.look_at(Vector3(-228.0, 14.0, -175.0), Vector3.UP)
	await _snap("s2_05_forest_hills_terrain.png")

	# 6. Nighttime Downtown + Glowing Streetlights & Building Windows (with RyuDX in foreground)
	sw.set_time_preset("night")
	sw.set_weather("clear")
	player.global_position = Vector3(2.8, 0.25, -72.0)
	player.model_pivot.rotation.y = PI
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-10.0, 8.5, -52.0)
	cam.look_at(Vector3(8.0, 10.0, -135.0), Vector3.UP)
	await _snap("s2_06_night_downtown_lights.png")

	print("All 6 Stage 2 QA screenshots captured successfully.")
	get_tree().quit(0)
