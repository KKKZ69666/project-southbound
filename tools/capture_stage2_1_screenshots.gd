extends Node
## Captures 4 live 1280x720 screenshots of the Stage 2.1 Extreme Map Expansion landmarks:
## 1. City Hall, Shopping Complex & 14-story Office Tower (Civic Center)
## 2. Residential School Campus & Outer Suburbs
## 3. Sungai Selatan River Bridge, Agricultural Fields & Rural Village
## 4. Mountain Relay Facility & Highland Forest Viewpoint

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
	cam.far = 1400.0
	add_child(cam)
	cam.current = true

	# 1. Civic Center — City Hall, Shopping Complex, Roundabout & Bus Shelter (14:30 Clear)
	tm.set_time(14.5, 0.0, 1)
	wm.set_weather_instant("CLEAR")
	sw._update_lighting()
	player.global_position = Vector3(0.0, 0.25, -288.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-16.0, 16.0, -268.0)
	cam.look_at(Vector3(4.0, 10.0, -352.0), Vector3.UP)
	await _snap("s21_01_civic_cityhall_mall.png")

	# 2. Outer Residential Suburbs & School Campus (SMA Harapan 87) (10:15 Clear)
	tm.set_time(10.25, 0.0, 1)
	sw._update_lighting()
	var sc_y := TerrainSampler.get_height(-336.0, -28.0)
	player.global_position = Vector3(-310.0, TerrainSampler.get_height(-310.0, 0.0) + 0.3, 0.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-302.0, TerrainSampler.get_height(-302.0, 18.0) + 14.0, 18.0)
	cam.look_at(Vector3(-336.0, sc_y + 3.0, -28.0), Vector3.UP)
	await _snap("s21_02_school_suburbs.png")

	# 3. Sungai Selatan River Bridge, Agricultural Fields & Rural Farm (15:30 Clear)
	tm.set_time(15.5, 0.0, 1)
	sw._update_lighting()
	player.global_position = Vector3(312.0, 1.2, 0.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(282.0, 16.0, 42.0)
	cam.look_at(Vector3(346.0, 1.0, -18.0), Vector3.UP)
	await _snap("s21_03_river_bridge_countryside.png")

	# 4. Mountain Relay Facility & Highland Pine Forest (16:45 Partly Cloudy)
	tm.set_time(16.75, 0.0, 1)
	wm.set_weather_instant("PARTLY_CLOUDY")
	sw._update_lighting()
	var fy := TerrainSampler.get_height(-378.0, -455.0)
	player.global_position = Vector3(-378.0, fy + 0.3, -455.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-348.0, fy + 16.0, -430.0)
	cam.look_at(Vector3(-384.0, fy + 8.0, -472.0), Vector3.UP)
	await _snap("s21_04_mountain_relay_forest.png")

	print("All 4 Stage 2.1 QA screenshots captured successfully.")
	get_tree().quit(0)
