extends Node
## Captures 4 live 1280x720 screenshots showcasing the Stage 2.2 Complete Graphics Overhaul:
## 1. Atmospheric Scattering Sky + Animated Cumulus Clouds + Downtown Civic Center (HIGH)
## 2. Coastal Lighthouse + Sun Halo + Lit Sunset Clouds + Advanced Ocean Waves (ULTRA)
## 3. Flowing Sungai Selatan River + PBR Normal-Mapped Countryside Hills (HIGH)
## 4. Nighttime Downtown with Starry Sky, Controlled Bloom, Night OmniLights & Rain (HIGH)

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
	await _wait_frames(5)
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
	PlayerInput.input_locked = false

	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 1400.0
	add_child(cam)
	cam.current = true

	# 1. Downtown Skyline + Atmospheric Scattering Sky + Cumulus Clouds (HIGH, 15:15 Partly Cloudy)
	GameSettings.apply_graphics_preset("high")
	tm.set_time(15.25, 0.0, 1)
	wm.set_weather_instant("PARTLY_CLOUDY")
	sw._update_lighting()
	player.global_position = Vector3(2.0, 0.25, -78.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-16.0, 14.0, -56.0)
	cam.look_at(Vector3(6.0, 14.0, -155.0), Vector3.UP)
	await _snap("s22_01_sky_clouds_downtown_high.png")

	# 2. Coastal Lighthouse + Golden Sunset Clouds + Sun Halo + Advanced Ocean (ULTRA, 17:45 Partly Cloudy)
	GameSettings.apply_graphics_preset("ultra")
	tm.set_time(17.75, 0.0, 1)
	wm.set_weather_instant("PARTLY_CLOUDY")
	sw._update_lighting()
	player.global_position = Vector3(-240.0, TerrainSampler.get_height(-240.0, 168.0) + 0.3, 168.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-212.0, 15.0, 162.0)
	cam.look_at(Vector3(-258.0, 13.0, 206.0), Vector3.UP)
	await _snap("s22_02_coastal_sunset_ultra.png")

	# 3. Flowing River Sungai Selatan + Bridges + PBR Countryside Hills (HIGH, 14:30 Clear)
	GameSettings.apply_graphics_preset("high")
	tm.set_time(14.5, 0.0, 1)
	wm.set_weather_instant("CLEAR")
	sw._update_lighting()
	player.global_position = Vector3(312.0, 1.2, 0.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(282.0, 16.0, 42.0)
	cam.look_at(Vector3(344.0, 2.0, -18.0), Vector3.UP)
	await _snap("s22_03_river_pbr_countryside.png")

	# 4. Nighttime Downtown + Starry Sky + Controlled Bloom + Night OmniLights (HIGH, 22:00 Clear)
	tm.set_time(22.0, 0.0, 1)
	wm.set_weather_instant("CLEAR")
	sw._update_lighting()
	player.global_position = Vector3(2.0, 0.25, -80.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-12.0, 10.0, -56.0)
	cam.look_at(Vector3(6.0, 12.0, -148.0), Vector3.UP)
	await _snap("s22_04_night_stars_bloom_lamps.png")

	print("All 4 Stage 2.2 QA screenshots captured successfully.")
	get_tree().quit(0)
