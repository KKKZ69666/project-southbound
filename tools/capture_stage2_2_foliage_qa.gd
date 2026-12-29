extends Node
## Captures 5 live 1280x720 screenshots showcasing the Stage 2.2 Texture,
## Vegetation, Foliage, Grass, and Water Overhaul:
## 1. Countryside low-angle close-up: dense 3D lush & tall dry grass, wildflowers, leafy trees
## 2. Forest & Mountains eye-level: feathery pine trees, fern undergrowth, bushes, dirt trail
## 3. Downtown street-level: weathered asphalt with double yellow lines, sidewalks, urban trees
## 4. Sungai Selatan river: flowing water, bridges, dense lush riverbank ferns & grasses
## 5. Coastal shoreline: wet-sand transition band, palms, coastal grass, ocean waves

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
	PlayerInput.input_locked = false

	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 1400.0
	add_child(cam)
	cam.current = true

	GameSettings.apply_graphics_preset("high")
	tm.set_time(15.0, 0.0, 1)
	wm.set_weather_instant("PARTLY_CLOUDY")
	sw._update_lighting()

	# 1. Countryside grassy hillside close-up: dense 3D grass, wildflowers, leafy broadleaf/tropical trees
	var p1 := Vector3(355.0, TerrainSampler.get_height(355.0, -210.0), -210.0)
	player.global_position = p1 + Vector3(0.0, 0.3, 0.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = p1 + Vector3(0.0, 2.2, 0.0)
	var t1 := Vector3(395.0, TerrainSampler.get_height(395.0, -245.0) + 2.5, -245.0)
	cam.look_at(t1, Vector3.UP)
	await _snap("s22_fol_01_grass_hillside.png")

	# 2. Forest & Mountains eye-level: feathery pines, dense ferns, bushes, rolling forest floor
	var p2 := Vector3(-285.0, TerrainSampler.get_height(-285.0, -230.0), -230.0)
	player.global_position = p2 + Vector3(0.0, 0.3, 0.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = p2 + Vector3(0.0, 2.4, 0.0)
	var t2 := Vector3(-340.0, TerrainSampler.get_height(-340.0, -275.0) + 4.5, -275.0)
	cam.look_at(t2, Vector3.UP)
	await _snap("s22_fol_02_forest_pines_ferns.png")

	# 3. Downtown street-level: weathered asphalt with double yellow lines, sidewalks, urban trees
	var p3 := Vector3(1.5, TerrainSampler.get_height(1.5, -52.0), -52.0)
	player.global_position = p3 + Vector3(8.0, 0.3, 0.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = p3 + Vector3(0.0, 2.6, 0.0)
	cam.look_at(Vector3(1.5, 4.0, -120.0), Vector3.UP)
	await _snap("s22_fol_03_asphalt_road_urban.png")

	# 4. Sungai Selatan river: flowing water, lush riverbank ferns & grasses, countryside bridge
	var p4 := Vector3(315.0, TerrainSampler.get_height(315.0, 34.0), 34.0)
	player.global_position = p4 + Vector3(0.0, 0.3, 0.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = p4 + Vector3(-18.0, 6.5, 22.0)
	cam.look_at(Vector3(336.0, 0.5, -14.0), Vector3.UP)
	await _snap("s22_fol_04_river_lush_banks.png")

	# 5. Coastal shoreline: wet-sand transition band, palms, coastal grass, ocean waves (16:45 warm light)
	tm.set_time(16.75, 0.0, 1)
	sw._update_lighting()
	var p5 := Vector3(-185.0, TerrainSampler.get_height(-185.0, 205.0), 205.0)
	player.global_position = p5 + Vector3(0.0, 0.3, 0.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = p5 + Vector3(0.0, 5.5, -18.0)
	cam.look_at(Vector3(-230.0, 0.0, 248.0), Vector3.UP)
	await _snap("s22_fol_05_coastal_wet_shore.png")

	print("All 5 Stage 2.2 Foliage/Texture/Water QA screenshots captured successfully.")
	get_tree().quit(0)
