extends Node
## Captures live 1280x720 screenshots of Extended Stage 2 regions, fixed road intersections,
## new landmarks (Lighthouse, Parking Garage, Neighborhood Park), Sunrise/Sunset/Rain/Fog, and 24h HUD clock.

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
	var tm := sw.time_manager
	var wm := sw.weather_manager
	var streamer := world.world_streamer
	sw.cycle_enabled = false
	wm.auto_weather_enabled = false

	if hud._title_panel:
		hud._title_panel.visible = false
	PlayerInput.input_locked = false
	GameSettings.apply_graphics_preset("high")

	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 1100.0
	add_child(cam)
	cam.current = true

	# 1. Expanded Downtown Financial District, Parking Garage & Fixed Intersection + 24h Clock HUD (15:00 Clear)
	tm.set_time(15.0, 0.0, 1)
	wm.set_weather_instant("CLEAR")
	sw._update_lighting()
	player.global_position = Vector3(0.0, 0.25, -172.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-16.0, 15.0, -150.0)
	cam.look_at(Vector3(10.0, 11.0, -230.0), Vector3.UP)
	await _snap("ext2_01_expanded_downtown_garage.png")

	# 2. Tanjung Mercusuar Coastal Lighthouse Headland at Golden Sunset (17:45 Partly Cloudy)
	tm.set_time(17.0, 45.0, 1)
	wm.set_weather_instant("PARTLY_CLOUDY")
	sw._update_lighting()
	player.global_position = Vector3(-240.0, TerrainSampler.get_height(-240.0, 168.0) + 0.3, 168.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-212.0, 16.0, 164.0)
	cam.look_at(Vector3(-258.0, 12.0, 206.0), Vector3.UP)
	await _snap("ext2_02_lighthouse_sunset.png")

	# 3. Residential Bukit Permai — Fixed Sidewalk Intersection + Neighborhood Park + Deep Mountain Ridge (09:30 Clear)
	tm.set_time(9.0, 30.0, 1)
	wm.set_weather_instant("CLEAR")
	sw._update_lighting()
	player.global_position = Vector3(-132.0, TerrainSampler.get_height(-132.0, -20.0) + 0.3, -20.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-126.0, 13.0, 28.0)
	cam.look_at(Vector3(-148.0, 4.0, -88.0), Vector3.UP)
	await _snap("ext2_03_residential_park_fixed_roads.png")

	# 4. Rainy Night in Downtown + Wet Asphalt + Glowing Windows & Streetlamps (21:30 Heavy Rain)
	tm.set_time(21.0, 30.0, 1)
	wm.set_weather_instant("HEAVY_RAIN")
	sw._update_lighting()
	player.global_position = Vector3(2.0, 0.25, -80.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-11.0, 8.5, -58.0)
	cam.look_at(Vector3(6.0, 9.0, -142.0), Vector3.UP)
	await _wait_frames(18) # Let rain particles fall into frame
	await _snap("ext2_04_rainy_night_downtown.png")

	print("All 4 Extended Stage 2 QA screenshots captured successfully.")
	get_tree().quit(0)
