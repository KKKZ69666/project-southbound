extends Node
## Captures 6 live 1280x720 screenshots verifying the MILESTONE 87 Comprehensive Graphics Enhancement
## across Main Menu, HUD/Minimap, Golden Hour Lighting, RyuDX & Surya 87 Sedan PBR, Weathered Roads,
## Textured Night Windows, Feathery Palms, and Ocean Water.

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

	GameSettings.apply_graphics_preset("high")
	tm.set_time(17.15, 0.0, 1)
	wm.set_weather_instant("PARTLY_CLOUDY")
	sw._update_lighting()

	# 1. Main Menu over live golden-hour Simpang 87
	if hud._title_panel:
		hud._title_panel.visible = true
	if hud._gameplay_root:
		hud._gameplay_root.visible = false
	await _snap("gref_01_main_menu.png")

	# 2. Live Gameplay HUD + Minimap + RyuDX + Feathery Palms + Golden Hour (17:20)
	if hud._title_panel:
		hud._title_panel.visible = false
	if hud._gameplay_root:
		hud._gameplay_root.visible = true
	PlayerInput.input_locked = false
	tm.set_time(17.30, 0.0, 1)
	sw._update_lighting()
	player.global_position = Vector3(-4.0, 0.25, 22.0)
	player.model_pivot.rotation.y = PI
	streamer.force_update_for_position(player.global_position)
	await _snap("gref_02_golden_hour_street_hud.png")

	# Custom camera for close-up & architectural shots (keep HUD hidden for clean world shots)
	var cam := Camera3D.new()
	cam.fov = 58.0
	cam.far = 1400.0
	add_child(cam)
	cam.current = true
	hud._gameplay_root.visible = false

	# 3. RyuDX + Surya 87 Sedan PBR Close-Up at Dusk (Clearcoat, Chrome, Glowing Taillights)
	tm.set_time(18.05, 0.0, 1)
	wm.set_weather_instant("CLEAR")
	sw._update_lighting()
	player.global_position = Vector3(15.2, 0.22, 17.5)
	player.model_pivot.rotation.y = deg_to_rad(65.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(14.8, 1.85, 23.2)
	cam.look_at(Vector3(17.4, 1.05, 17.5), Vector3.UP)
	await _snap("gref_03_sedan_ryudx_closeup.png")

	# 4. Downtown Avenue — Weathered Asphalt Shader (tire tracks, shoulder stripes, double yellow) + Warmed Towers + Feathery Palms (08:30 Morning)
	tm.set_time(8.5, 0.0, 1)
	wm.set_weather_instant("PARTLY_CLOUDY")
	sw._update_lighting()
	player.global_position = Vector3(8.5, 0.25, -80.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(1.5, 2.8, -72.0)
	cam.look_at(Vector3(1.5, 6.0, -165.0), Vector3.UP)
	await _snap("gref_04_downtown_avenue_roads.png")

	# 5. Nighttime Downtown — Starry Sky, Glowing Warm Streetlamps & Individually Lit Office Windows (21:45)
	tm.set_time(21.75, 0.0, 1)
	wm.set_weather_instant("CLEAR")
	sw._update_lighting()
	player.global_position = Vector3(2.0, 0.25, -82.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = Vector3(-11.0, 9.5, -56.0)
	cam.look_at(Vector3(5.0, 14.0, -155.0), Vector3.UP)
	await _snap("gref_05_night_skyline_lamps.png")

	# 6. Coastal Golden Sunset — Rebuilt Feathery Palms, Wet Shoreline, Ocean Waves & Lighthouse (17:45 ULTRA)
	GameSettings.apply_graphics_preset("ultra")
	tm.set_time(17.75, 0.0, 1)
	wm.set_weather_instant("PARTLY_CLOUDY")
	sw._update_lighting()
	var p6 := Vector3(-192.0, TerrainSampler.get_height(-192.0, 206.0), 206.0)
	player.global_position = p6 + Vector3(0.0, 0.3, 0.0)
	streamer.force_update_for_position(player.global_position)
	cam.global_position = p6 + Vector3(0.0, 4.8, -16.0)
	cam.look_at(Vector3(-242.0, 2.5, 232.0), Vector3.UP)
	await _snap("gref_06_coastal_palms_water.png")

	print("All 6 Graphics Reference Enhancement QA screenshots captured successfully.")
	get_tree().quit(0)
