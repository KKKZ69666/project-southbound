extends Node
## Captures 4 live 1280x720 screenshots showcasing Stage 3.1 Extended Living World Vehicle Ecosystem:
## 1. RyuDX driving Surya 87 Sedan with contextual Android Driving HUD & Speedometer
## 2. RyuDX riding Kilat R250 Sport Motorcycle leaning into a turn with chase camera
## 3. Downtown avenue with moving NPC traffic variety (Hatchback, SUV, Pickup, Van, Scooter)
## 4. Nighttime traffic with glowing headlights & ruby taillights

const OUT_DIR := "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/4dc65ab3-6cc8-46ac-875f-f6b03bd2619b"

func _ready() -> void:
	var packed := load("res://scenes/main/main.tscn") as PackedScene
	var main := packed.instantiate()
	add_child(main)
	call_deferred("_capture_all", main)

func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame

func _wait_phys(n: int) -> void:
	for _i in range(n):
		await get_tree().physics_frame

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
	var tm := main.get_node("TrafficManager") as TrafficManager
	var sw := world.sky_weather
	var streamer := world.world_streamer
	sw.cycle_enabled = false
	sw.weather_manager.auto_weather_enabled = false
	if hud._title_panel:
		hud._title_panel.visible = false
	if hud._gameplay_root:
		hud._gameplay_root.visible = true
	PlayerInput.input_locked = false

	GameSettings.apply_graphics_preset("high")
	sw.time_manager.set_time(16.75, 0.0, 1)
	sw.weather_manager.set_weather_instant("PARTLY_CLOUDY")
	sw._update_lighting()

	# 1. RyuDX driving Surya 87 Sedan on Downtown Avenue with Android Driving HUD
	var sedan: VehicleBase = tm.parked_vehicles[3] # Sedan
	sedan.global_position = Vector3(3.1, 0.25, -75.0)
	sedan.rotation.y = PI
	sedan.interactable.execute(player)
	streamer.force_update_for_position(sedan.global_position)
	PlayerInput.touch_gas_held = true
	await _wait_phys(38)
	PlayerInput.touch_gas_held = false
	await _snap("s31_01_driving_car_hud.png")
	PlayerInput.trigger_touch_exit_vehicle()
	await _wait_phys(5)

	# 2. RyuDX riding Kilat R250 Sport Motorcycle leaning into a turn with Driving HUD
	var moto: VehicleBase = tm.parked_vehicles[1] # moto_sport
	moto.global_position = Vector3(-3.1, 0.25, -100.0)
	moto.rotation.y = PI
	moto.interactable.execute(player)
	streamer.force_update_for_position(moto.global_position)
	PlayerInput.touch_gas_held = true
	PlayerInput.touch_steer_right_held = true
	await _wait_phys(34)
	await _snap("s31_02_riding_moto_lean.png")
	PlayerInput.touch_gas_held = false
	PlayerInput.touch_steer_right_held = false
	PlayerInput.trigger_touch_exit_vehicle()
	await _wait_phys(5)

	# Free camera for fleet showcase & night traffic shots
	var cam := Camera3D.new()
	cam.fov = 58.0
	cam.far = 1400.0
	add_child(cam)
	cam.current = true
	hud._gameplay_root.visible = false

	# 3. Lineup of distinct traffic & parked vehicles along Downtown Avenue (Daytime)
	sw.time_manager.set_time(14.8, 0.0, 1)
	sw._update_lighting()
	var showcase_ids := ["hatchback", "suv", "pickup", "utility_van", "moto_standard", "moto_scooter"]
	for i in range(mini(showcase_ids.size(), tm.traffic_vehicles.size())):
		var v := tm.traffic_vehicles[i]
		v.ai_road_axis = "z"
		v.ai_road_coord = 0.0
		v.ai_dir = -1.0 if (i % 2 == 0) else 1.0
		v.global_position = Vector3(-3.1 if (i % 2 == 0) else 3.1, 0.22, -92.0 - float(i) * 9.5)
		v.rotation.y = PI if (i % 2 == 0) else 0.0
		v.visible = true
	cam.global_position = Vector3(-11.5, 4.4, -76.0)
	cam.look_at(Vector3(0.0, 1.2, -118.0), Vector3.UP)
	await _snap("s31_03_traffic_avenue_variety.png")

	# 4. Nighttime traffic with glowing headlights & ruby taillights (21:45)
	sw.time_manager.set_time(21.75, 0.0, 1)
	sw.weather_manager.set_weather_instant("CLEAR")
	sw._update_lighting()
	for v in tm.traffic_vehicles:
		v.set_headlights(true)
	cam.global_position = Vector3(11.0, 4.2, -78.0)
	cam.look_at(Vector3(0.0, 1.4, -120.0), Vector3.UP)
	await _snap("s31_04_night_headlights_traffic.png")

	print("All 4 Stage 3.1 Vehicle Ecosystem QA screenshots captured successfully.")
	get_tree().quit(0)
